import 'dart:convert';
import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../models/task_dashboard_data.dart';
import '../models/user_role.dart';
import '../services/task_dashboard_service.dart';
import '../widgets/prawah_navigation.dart';

class TaskDetailsPage extends StatefulWidget {
  const TaskDetailsPage({
    super.key,
    required this.taskId,
    required this.taskDashboardService,
    this.employeeProfile,
    this.workerNames = const [],
    this.workerContacts = const [],
    this.crewLeaderContact,
    this.crewLeaderName,
    this.inspectorId,
    this.onBackPressed,
  });

  final String taskId;
  final TaskDashboardService taskDashboardService;
  final EmployeeProfile? employeeProfile;
  final List<String> workerNames;
  final List<EmployeeContact> workerContacts;
  final EmployeeContact? crewLeaderContact;
  final String? crewLeaderName;
  final String? inspectorId;
  final VoidCallback? onBackPressed;

  @override
  State<TaskDetailsPage> createState() => _TaskDetailsPageState();
}

class _TaskDetailsPageState extends State<TaskDetailsPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  static DateTime? _lastNominatimRequestAt;

  TaskRecord? _task;
  List<TaskEvidence> _evidence = const [];
  final List<_EvidenceDraft> _draftEvidence = [];
  StreamSubscription<TaskRecord>? _taskSubscription;
  Timer? _taskPollingTimer;
  Timer? _realtimeRetryTimer;
  Object? _loadError;
  bool _isLoading = true;
  bool _isActionRunning = false;
  bool _isPreparingBlockedSubmission = false;
  bool _isPollingTask = false;
  String? _syncWarning;
  final TextEditingController _feedbackController = TextEditingController();
  final TextEditingController _inspectionRemarksController =
      TextEditingController();
  final ScrollController _pageScrollController = ScrollController();

  void _goToHome() {
    final onBackPressed = widget.onBackPressed;
    if (onBackPressed != null) {
      onBackPressed();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadTask());
  }

  @override
  void dispose() {
    unawaited(_taskSubscription?.cancel());
    _taskPollingTimer?.cancel();
    _realtimeRetryTimer?.cancel();
    _feedbackController.dispose();
    _inspectionRemarksController.dispose();
    _pageScrollController.dispose();
    super.dispose();
  }

  bool get _isCrewLeader {
    final profile = widget.employeeProfile;
    return profile?.role == UserRole.crewLeader;
  }

  bool get _isInspector => widget.employeeProfile?.role == UserRole.inspector;

  Future<void> _loadTask() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final task = await widget.taskDashboardService.loadTaskDetails(
        widget.taskId,
      );
      if (!mounted) return;
      setState(() {
        _task = task;
        if (_feedbackController.text.isEmpty) {
          _feedbackController.text =
              task.blockedReason ?? task.taskFeedback ?? '';
        }
        if (_inspectionRemarksController.text.isEmpty) {
          _inspectionRemarksController.text = task.inspectionRemarks ?? '';
        }
        _isLoading = false;
      });
      await _loadWorkflowData();
      _subscribeToTask();
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stackTrace),
      );
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadWorkflowData() async {
    final service = widget.taskDashboardService;
    if (service is! SupabaseTaskDashboardService) return;
    try {
      final evidence = await service.loadTaskEvidence(widget.taskId);
      if (!mounted) return;
      setState(() {
        _evidence = evidence;
      });
    } on Exception catch (_) {
      // Task data remains usable when optional evidence/history tables are unavailable.
    }
  }

  void _subscribeToTask() {
    final service = widget.taskDashboardService;
    if (service is! SupabaseTaskDashboardService) return;
    unawaited(_taskSubscription?.cancel());
    _taskSubscription = service
        .subscribeToTask(widget.taskId)
        .listen(
          (task) {
            if (!mounted) return;
            _taskPollingTimer?.cancel();
            _taskPollingTimer = null;
            _realtimeRetryTimer?.cancel();
            _realtimeRetryTimer = null;
            setState(() {
              _task = task;
              _syncWarning = null;
            });
            unawaited(_loadWorkflowData());
          },
          onError: (Object error) {
            debugPrint('Task Realtime subscription unavailable: $error');
            _startTaskRefreshFallback(service);
          },
        );
  }

  void _startTaskRefreshFallback(SupabaseTaskDashboardService service) {
    if (!mounted) return;
    setState(() {
      _syncWarning =
          'Live updates are unavailable. Checking for changes periodically.';
    });
    _taskPollingTimer ??= Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_refreshTaskFromBackend(service)),
    );
    _realtimeRetryTimer ??= Timer.periodic(
      const Duration(seconds: 60),
      (_) => _subscribeToTask(),
    );
  }

  Future<void> _refreshTaskFromBackend(
    SupabaseTaskDashboardService service,
  ) async {
    if (_isPollingTask || !mounted) return;
    _isPollingTask = true;
    try {
      final task = await service.loadTaskDetails(widget.taskId);
      if (!mounted) return;
      setState(() => _task = task);
      await _loadWorkflowData();
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'task status polling fallback',
        ),
      );
    } finally {
      _isPollingTask = false;
    }
  }

  Future<void> _startTask() async {
    final service = widget.taskDashboardService;
    if (service is! SupabaseTaskDashboardService || !_isCrewLeader) return;
    await _runAction(
      () => service.transitionTask(
        taskId: widget.taskId,
        action: 'in_progress',
        details: {'feedback': _feedbackController.text.trim()},
      ),
    );
  }

  void _markBlocked() {
    setState(() {
      _isPreparingBlockedSubmission = true;
      _feedbackController.clear();
    });
  }

  void _cancelBlockedSubmission() {
    setState(() {
      _isPreparingBlockedSubmission = false;
      _feedbackController.text =
          _task?.taskFeedback ?? _task?.blockedReason ?? '';
    });
  }

  Future<void> _submitBlockedTask() async {
    final reason = _feedbackController.text.trim();
    if (reason.isEmpty) return;
    final service = widget.taskDashboardService;
    if (service is! SupabaseTaskDashboardService ||
        !_isCrewLeader ||
        _normalizeStatus(_task?.status) != 'in_progress') {
      return;
    }
    await _runAction(
      () => service.transitionTask(
        taskId: widget.taskId,
        action: 'blocked',
        details: {'blocked_reason': reason},
      ),
    );
  }

  Future<void> _runAction(Future<TaskRecord> Function() action) async {
    setState(() => _isActionRunning = true);
    try {
      final task = await action();
      if (!mounted) return;
      setState(() {
        _task = task;
        if (_normalizeStatus(task.status) == 'blocked') {
          _isPreparingBlockedSubmission = false;
        }
      });
      await _loadWorkflowData();
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  Future<void> _captureImage() async {
    if (_draftEvidence.length >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A maximum of 3 evidence images is allowed.'),
        ),
      );
      return;
    }

    if (!await Geolocator.isLocationServiceEnabled()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Turn on GPS to capture geotagged evidence.'),
        ),
      );
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Location permission is required for geotagged evidence.',
          ),
        ),
      );
      return;
    }

    List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } on CameraException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to access the device camera: $error')),
      );
      return;
    }
    if (!mounted) return;
    if (cameras.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No device camera is available.')),
      );
      return;
    }

    final backCameras = cameras
        .where((camera) => camera.lensDirection == CameraLensDirection.back)
        .toList();
    final camera = backCameras.isNotEmpty ? backCameras.first : cameras.first;
    final capture = await Navigator.of(context)
        .push<({Uint8List bytes, DateTime capturedAt})>(
          MaterialPageRoute<({Uint8List bytes, DateTime capturedAt})>(
            builder: (_) => _TaskCameraCapturePage(camera: camera),
          ),
        );
    if (capture == null) return;

    Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on TimeoutException catch (error) {
      _reportLocationFailure(error);
      return;
    } on LocationServiceDisabledException catch (error) {
      _reportLocationFailure(error);
      return;
    } on PermissionDeniedException catch (error) {
      _reportLocationFailure(error);
      return;
    }

    if (!mounted) return;
    final draft = _EvidenceDraft(
      bytes: capture.bytes,
      fileName: '${capture.capturedAt.microsecondsSinceEpoch}.jpg',
      latitude: position.latitude,
      longitude: position.longitude,
      capturedAt: capture.capturedAt,
      isResolvingAddress: true,
    );
    setState(() {
      _draftEvidence.add(draft);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pageScrollController.hasClients) {
        _pageScrollController.animateTo(
          _pageScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
    await _resolveDraftAddress(draft);
  }

  Future<void> _resolveDraftAddress(_EvidenceDraft draft) async {
    final index = _draftEvidence.indexWhere(
      (item) => item.fileName == draft.fileName,
    );
    if (index < 0) return;
    setState(() {
      _draftEvidence[index] = _draftEvidence[index].copyWith(
        capturedAddress: null,
        isResolvingAddress: true,
      );
    });

    String? address;
    try {
      final placemarks = await Geocoding(locale: const Locale('en', 'IN'))
          .placemarkFromCoordinates(draft.latitude, draft.longitude)
          .timeout(const Duration(seconds: 3));
      if (placemarks.isNotEmpty) {
        final placemark = placemarks.first;
        final parts =
            <String?>[
                  placemark.name,
                  placemark.street,
                  placemark.subThoroughfare,
                  placemark.thoroughfare,
                  placemark.subLocality,
                  placemark.locality,
                  placemark.subAdministrativeArea,
                  placemark.administrativeArea,
                  placemark.postalCode,
                  placemark.country,
                ]
                .whereType<String>()
                .map((part) => part.trim())
                .where((part) => part.isNotEmpty)
                .toList();
        final uniqueParts = <String>[];
        for (final part in parts) {
          if (!uniqueParts.any(
            (existing) => existing.toLowerCase() == part.toLowerCase(),
          )) {
            uniqueParts.add(part);
          }
        }
        final resolvedAddress = uniqueParts.join(', ');
        if (resolvedAddress.isNotEmpty) address = resolvedAddress;
      }
    } on TimeoutException {
      debugPrint('Task image address lookup timed out.');
    } on PlatformException catch (error) {
      debugPrint('Task image address lookup failed: ${error.message}');
    } on MissingPluginException catch (error) {
      debugPrint('Task image address lookup is unsupported: $error');
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'task evidence address lookup',
        ),
      );
    }

    if (address == null) {
      try {
        address = await _lookupNominatimAddress(
          draft.latitude,
          draft.longitude,
        );
      } on TimeoutException {
        debugPrint('OpenStreetMap address lookup timed out.');
      } catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'OpenStreetMap address lookup',
          ),
        );
      }
    }

    if (!mounted) return;
    final updatedIndex = _draftEvidence.indexWhere(
      (item) => item.fileName == draft.fileName,
    );
    if (updatedIndex < 0) return;
    setState(() {
      _draftEvidence[updatedIndex] = _draftEvidence[updatedIndex].copyWith(
        capturedAddress: address,
        isResolvingAddress: false,
      );
    });
    if (address == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Photo and GPS coordinates were saved, but the address could not be resolved. Retry address lookup before submitting.',
          ),
        ),
      );
    }
  }

  Future<String?> _lookupNominatimAddress(
    double latitude,
    double longitude,
  ) async {
    final now = DateTime.now();
    const minimumInterval = Duration(seconds: 1);
    final previousRequest = _lastNominatimRequestAt;
    final nextRequestAt = previousRequest == null
        ? now
        : previousRequest.add(minimumInterval);
    final scheduledRequestAt = nextRequestAt.isAfter(now) ? nextRequestAt : now;
    _lastNominatimRequestAt = scheduledRequestAt;
    final wait = scheduledRequestAt.difference(now);
    if (wait > Duration.zero) {
      await Future<void>.delayed(wait);
    }

    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2',
      'lat': latitude.toStringAsFixed(6),
      'lon': longitude.toStringAsFixed(6),
      'zoom': '18',
      'addressdetails': '1',
      'accept-language': 'en-IN',
    });
    final response = await http
        .get(
          uri,
          headers: const {
            'User-Agent': 'PrawahSaarthi/1.0 (+https://github.com/Ravii-ii/Prawah_Saarthi)',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw http.ClientException(
        'OpenStreetMap returned HTTP ${response.statusCode}.',
        uri,
      );
    }
    final payload = jsonDecode(response.body);
    if (payload is! Map<String, dynamic>) return null;
    final displayName = payload['display_name'];
    if (displayName is String && displayName.trim().isNotEmpty) {
      return displayName.trim();
    }
    return null;
  }

  Future<void> _submitTask() async {
    final service = widget.taskDashboardService;
    if (service is! SupabaseTaskDashboardService ||
        !_isCrewLeader ||
        _normalizeStatus(_task?.status) != 'in_progress' ||
        _draftEvidence.isEmpty ||
        _draftEvidence.any(
          (evidence) => evidence.capturedAddress?.trim().isNotEmpty != true,
        )) {
      return;
    }

    setState(() => _isActionRunning = true);
    try {
      await service.submitTaskWithEvidence(
        taskId: widget.taskId,
        evidence: [
          for (final draft in _draftEvidence)
            TaskEvidenceUpload(
              bytes: draft.bytes,
              fileName: draft.fileName,
              latitude: draft.latitude,
              longitude: draft.longitude,
              capturedAt: draft.capturedAt.toIso8601String(),
              capturedAddress: draft.capturedAddress ?? '',
            ),
        ],
        feedback: _feedbackController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _draftEvidence.clear();
        _task = _task;
      });
      await _loadTask();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Task submitted successfully. Awaiting verification.'),
        ),
      );
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Submission failed: $error')));
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  Future<void> _reviewTask(String action) async {
    final service = widget.taskDashboardService;
    final status = _normalizeStatus(_task?.status);
    if (service is! SupabaseTaskDashboardService ||
        !_isInspector ||
        (status != 'inspection_pending' && status != 'submitted')) {
      return;
    }

    setState(() => _isActionRunning = true);
    try {
      final task = await service.reviewTaskWithEvidence(
        taskId: widget.taskId,
        action: action,
        evidence: [
          for (final draft in _draftEvidence)
            TaskEvidenceUpload(
              bytes: draft.bytes,
              fileName: draft.fileName,
              latitude: draft.latitude,
              longitude: draft.longitude,
              capturedAt: draft.capturedAt.toIso8601String(),
              capturedAddress: draft.capturedAddress ?? '',
            ),
        ],
        remarks: _inspectionRemarksController.text,
      );
      if (!mounted) return;
      setState(() {
        _task = task;
        _draftEvidence.clear();
      });
      await _loadWorkflowData();
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Inspection failed: $error')));
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
        onBackPressed: _goToHome,
      ),
      endDrawer: PrawahNavigationDrawer(
        items: [
          PrawahDrawerItem(
            label: 'Home',
            icon: Icons.space_dashboard_outlined,
            onTap: _goToHome,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? _TaskDetailsError(onRetry: _loadTask)
          : _task == null
          ? const Center(child: Text('Task details are unavailable.'))
          : _buildContent(),
    );
  }

  void _reportLocationFailure(Object error) {
    debugPrint('Task image GPS lookup failed: $error');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'GPS location unavailable. Image was not accepted: $error',
        ),
      ),
    );
  }

  Widget _buildContent() {
    final task = _task!;
    final normalizedStatus = _normalizeStatus(task.status);
    final status =
        _isInspector &&
            (normalizedStatus == 'submitted' ||
                normalizedStatus == 'inspection_pending')
        ? 'Inspection Pending'
        : task.status ?? 'Not provided';
    final canStart =
        _isCrewLeader &&
        const {
          'created',
          'assigned',
          'accepted',
          'pending',
        }.contains(normalizedStatus);
    final canBlock = _isCrewLeader && normalizedStatus == 'in_progress';
    final canSubmitBlocked =
        _isCrewLeader &&
        normalizedStatus == 'in_progress' &&
        _isPreparingBlockedSubmission &&
        _feedbackController.text.trim().isNotEmpty &&
        !_isActionRunning;
    final canSubmit =
        _isCrewLeader &&
        normalizedStatus == 'in_progress' &&
        !_isPreparingBlockedSubmission &&
        _draftEvidence.isNotEmpty &&
        _draftEvidence.every(
          (evidence) => evidence.capturedAddress?.trim().isNotEmpty == true,
        ) &&
        !_isActionRunning;
    final submittedStatus = normalizedStatus == 'submitted';
    final canInspect =
        _isInspector &&
        (normalizedStatus == 'inspection_pending' ||
            normalizedStatus == 'submitted');
    final canReview =
        !_isActionRunning &&
        _draftEvidence.every(
          (evidence) => evidence.capturedAddress?.trim().isNotEmpty == true,
        );
    final canEditFeedback =
        _isCrewLeader &&
        (normalizedStatus == 'created' ||
            normalizedStatus == 'assigned' ||
            normalizedStatus == 'accepted' ||
            normalizedStatus == 'in_progress');
    final inspectionUploaderIds = <String>{
      if (task.assignedInspectorId?.isNotEmpty == true)
        task.assignedInspectorId!,
      if (widget.inspectorId?.isNotEmpty == true) widget.inspectorId!,
      if (_isInspector) widget.employeeProfile!.userId,
    };
    final inspectionEvidence = _evidence
        .where(
          (evidence) => inspectionUploaderIds.contains(evidence.uploadedBy),
        )
        .toList();
    final teamEvidence = _evidence
        .where(
          (evidence) => !inspectionUploaderIds.contains(evidence.uploadedBy),
        )
        .toList();
    final evidenceSections = _isInspector
        ? [
            (
              title: 'Task Evidence - Uploaded by Team',
              uploaderLabel: 'Uploaded by Team',
              evidence: teamEvidence,
            ),
            (
              title: 'Inspection Evidence - Uploaded by Inspector',
              uploaderLabel: 'Uploaded by Inspector',
              evidence: inspectionEvidence,
            ),
          ]
        : [
            (
              title: 'Inspection Evidence - Uploaded by Inspector',
              uploaderLabel: 'Uploaded by Inspector',
              evidence: inspectionEvidence,
            ),
            (
              title: 'Task Evidence - Uploaded by Team',
              uploaderLabel: 'Uploaded by Team',
              evidence: teamEvidence,
            ),
          ];

    return ListView(
      controller: _pageScrollController,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        _TaskOverviewCard(
          task: task,
          workerNames: widget.workerNames,
          workerContacts: widget.workerContacts,
          crewLeaderContact: widget.crewLeaderContact,
          crewLeaderName: widget.crewLeaderName,
          isFieldWorker: widget.employeeProfile?.role == UserRole.fieldWorker,
          isInspector: _isInspector,
        ),
        const SizedBox(height: 10),
        _StatusCard(status: status, task: task),
        if (_syncWarning != null) ...[
          const SizedBox(height: 8),
          Card(
            color: const Color(0xFFFFF5E7),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _syncWarning!,
                style: const TextStyle(color: Color(0xFFA05A00)),
              ),
            ),
          ),
        ],
        if (canStart) ...[
          const SizedBox(height: 12),
          Card(
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: _isActionRunning ? null : _startTask,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Start Task'),
                ),
              ),
            ),
          ),
        ],
        if (canBlock && !_isPreparingBlockedSubmission) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Card(
              margin: EdgeInsets.zero,
              color: const Color(0xFFF0F6F3),
              child: InkWell(
                onTap: _isActionRunning ? null : _markBlocked,
                borderRadius: BorderRadius.circular(14),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                  child: Row(
                    children: [
                      Icon(
                        Icons.report_problem_outlined,
                        color: Color(0xFF087D68),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Mark as Blocked',
                          style: TextStyle(
                            color: Color(0xFF087D68),
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, color: Color(0xFF087D68)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
        if (normalizedStatus == 'blocked' ||
            canEditFeedback ||
            task.taskFeedback?.isNotEmpty == true) ...[
          const SizedBox(height: 12),
          _BlockedCard(
            task: task,
            controller: _feedbackController,
            canEdit: canEditFeedback,
            isBlocked: normalizedStatus == 'blocked',
            blockingMode: _isPreparingBlockedSubmission,
            feedbackTitle: _isInspector ? 'Team Feedback' : 'Task feedback',
            onFeedbackChanged: (_) => setState(() {}),
            onCancelBlocked: _isPreparingBlockedSubmission
                ? _cancelBlockedSubmission
                : null,
          ),
        ],
        if (_isCrewLeader &&
            normalizedStatus == 'in_progress' &&
            !_isPreparingBlockedSubmission) ...[
          const SizedBox(height: 12),
          _EvidenceUploadCard(
            title: 'Task Completion Evidence',
            draftEvidence: _draftEvidence,
            isActionRunning: _isActionRunning,
            onCapture: _captureImage,
            onRetryAddress: (index) =>
                _resolveDraftAddress(_draftEvidence[index]),
            onRemove: (index) => setState(() => _draftEvidence.removeAt(index)),
          ),
        ],
        if ((_isCrewLeader ||
                widget.employeeProfile?.role == UserRole.fieldWorker) &&
            task.inspectionRemarks?.isNotEmpty == true) ...[
          const SizedBox(height: 12),
          _InspectorFeedbackCard(remarks: task.inspectionRemarks!),
        ],
        for (final section in evidenceSections)
          if (section.evidence.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SubmittedEvidenceCard(
              title: section.title,
              uploaderLabel: section.uploaderLabel,
              evidence: section.evidence,
              service: widget.taskDashboardService,
            ),
          ],
        if (canInspect) ...[
          const SizedBox(height: 12),
          _EvidenceUploadCard(
            title: 'Add Inspection Evidence',
            draftEvidence: _draftEvidence,
            isActionRunning: _isActionRunning,
            onCapture: _captureImage,
            onRetryAddress: (index) =>
                _resolveDraftAddress(_draftEvidence[index]),
            onRemove: (index) => setState(() => _draftEvidence.removeAt(index)),
          ),
          const SizedBox(height: 12),
          _InspectionRemarksCard(controller: _inspectionRemarksController),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('rework-task-button'),
                  onPressed: canReview ? () => _reviewTask('rework') : null,
                  icon: const Icon(Icons.replay),
                  label: const Text('Rework'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('verify-task-button'),
                  onPressed: canReview ? () => _reviewTask('verified') : null,
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Verified'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: const Color(0xFF087D68),
                  ),
                ),
              ),
            ],
          ),
        ],
        if (_isCrewLeader && normalizedStatus == 'in_progress') ...[
          const SizedBox(height: 18),
          FilledButton(
            key: const Key('submit-task-button'),
            onPressed: _isPreparingBlockedSubmission
                ? (canSubmitBlocked ? _submitBlockedTask : null)
                : (canSubmit ? _submitTask : null),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: const Color(0xFF087D68),
            ),
            child: _isActionRunning
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    _isPreparingBlockedSubmission
                        ? 'Submit Blocked Task'
                        : 'Submit Task',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
        ],
        if (submittedStatus) ...[
          const SizedBox(height: 12),
          const Card(
            color: Color(0xFFEFF8F5),
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Task submitted successfully. Awaiting verification.',
                style: TextStyle(
                  color: Color(0xFF087D68),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _EvidenceDraft {
  const _EvidenceDraft({
    required this.bytes,
    required this.fileName,
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
    this.capturedAddress,
    this.isResolvingAddress = false,
  });

  final Uint8List bytes;
  final String fileName;
  final double latitude;
  final double longitude;
  final DateTime capturedAt;
  final String? capturedAddress;
  final bool isResolvingAddress;

  _EvidenceDraft copyWith({
    required String? capturedAddress,
    required bool isResolvingAddress,
  }) {
    return _EvidenceDraft(
      bytes: bytes,
      fileName: fileName,
      latitude: latitude,
      longitude: longitude,
      capturedAt: capturedAt,
      capturedAddress: capturedAddress,
      isResolvingAddress: isResolvingAddress,
    );
  }
}

class _TaskCameraCapturePage extends StatefulWidget {
  const _TaskCameraCapturePage({required this.camera});

  final CameraDescription camera;

  @override
  State<_TaskCameraCapturePage> createState() => _TaskCameraCapturePageState();
}

class _TaskCameraCapturePageState extends State<_TaskCameraCapturePage>
    with WidgetsBindingObserver {
  CameraController? _controller;
  String? _errorMessage;
  bool _isInitializing = true;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeCamera());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      final controller = _controller;
      _controller = null;
      if (controller != null) unawaited(controller.dispose());
    } else if (state == AppLifecycleState.resumed &&
        _controller == null &&
        !_isInitializing) {
      unawaited(_initializeCamera());
    }
  }

  Future<void> _initializeCamera() async {
    if (mounted) {
      setState(() {
        _isInitializing = true;
        _errorMessage = null;
      });
    }

    final controller = CameraController(
      widget.camera,
      ResolutionPreset.high,
      enableAudio: false,
    );
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      final previousController = _controller;
      setState(() {
        _controller = controller;
        _isInitializing = false;
      });
      await previousController?.dispose();
    } on CameraException catch (error) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _errorMessage = error.description ?? error.code;
        _isInitializing = false;
      });
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }
    setState(() => _isCapturing = true);
    try {
      final image = await controller.takePicture();
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      Navigator.of(context)
          .pop((bytes: bytes, capturedAt: DateTime.now().toUtc()));
    } on CameraException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Unable to capture image: ${error.description ?? error.code}',
          ),
        ),
      );
      setState(() => _isCapturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final previewSize = controller?.value.previewSize;
    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final previewWidth = previewSize == null
        ? 1.0
        : isPortrait
        ? previewSize.height
        : previewSize.width;
    final previewHeight = previewSize == null
        ? 1.0
        : isPortrait
        ? previewSize.width
        : previewSize.height;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Capture task evidence'),
      ),
      body: _isInitializing
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _errorMessage!,
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _initializeCamera,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : controller == null
          ? const Center(
              child: Text(
                'Camera is unavailable.',
                style: TextStyle(color: Colors.white),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: previewWidth,
                        height: previewHeight,
                        child: CameraPreview(controller),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 20,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: IconButton.filled(
                        tooltip: 'Take photo',
                        onPressed: _isCapturing ? null : _capture,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          fixedSize: const Size(68, 68),
                        ),
                        icon: _isCapturing
                            ? const SizedBox(
                                width: 26,
                                height: 26,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.camera_alt, size: 32),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _EvidenceUploadCard extends StatelessWidget {
  const _EvidenceUploadCard({
    required this.title,
    required this.draftEvidence,
    required this.isActionRunning,
    required this.onCapture,
    required this.onRetryAddress,
    required this.onRemove,
  });

  final String title;
  final List<_EvidenceDraft> draftEvidence;
  final bool isActionRunning;
  final Future<void> Function() onCapture;
  final ValueChanged<int> onRetryAddress;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            if (draftEvidence.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${draftEvidence.length}/3 photos captured',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: isActionRunning ? null : onCapture,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Capture Image'),
            ),
            for (var index = 0; index < draftEvidence.length; index++)
              _draftImage(index, draftEvidence[index]),
          ],
        ),
      ),
    );
  }

  Widget _draftImage(int index, _EvidenceDraft evidence) {
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: _EvidenceGeotagPreview(
                address: evidence.capturedAddress,
                isResolvingAddress: evidence.isResolvingAddress,
                latitude: evidence.latitude.toStringAsFixed(6),
                longitude: evidence.longitude.toStringAsFixed(6),
                capturedAt: _formatDateTime(
                  evidence.capturedAt.toIso8601String(),
                ),
                image: Image.memory(
                  evidence.bytes,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Center(child: Text('Photo preview unavailable.')),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Image ${index + 1}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (evidence.capturedAddress == null &&
                !evidence.isResolvingAddress)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => onRetryAddress(index),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry address lookup'),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => onRemove(index),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceGeotagPreview extends StatelessWidget {
  const _EvidenceGeotagPreview({
    required this.image,
    required this.address,
    required this.isResolvingAddress,
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
  });

  final Widget image;
  final String? address;
  final bool isResolvingAddress;
  final String latitude;
  final String longitude;
  final String capturedAt;

  @override
  Widget build(BuildContext context) {
    final addressLabel = address?.trim().isNotEmpty == true
        ? address!
        : isResolvingAddress
        ? 'Resolving address…'
        : 'Address unavailable';

    return Stack(
      alignment: Alignment.bottomLeft,
      children: [
        SizedBox(width: double.infinity, height: 220, child: image),
        Container(
          width: double.infinity,
          color: Colors.black.withValues(alpha: 0.72),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.location_on, color: Colors.white, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      addressLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Lat $latitude  •  Long $longitude',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              Text(
                capturedAt,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const Text(
                '© OpenStreetMap contributors',
                style: TextStyle(color: Colors.white70, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SubmittedEvidenceCard extends StatelessWidget {
  const _SubmittedEvidenceCard({
    required this.title,
    required this.uploaderLabel,
    required this.evidence,
    required this.service,
  });

  final String title;
  final String uploaderLabel;
  final List<TaskEvidence> evidence;
  final TaskDashboardService service;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            for (var index = 0; index < evidence.length; index++)
              _submittedImage(index, evidence[index]),
          ],
        ),
      ),
    );
  }

  Widget _submittedImage(int index, TaskEvidence evidence) {
    final supabaseService = service is SupabaseTaskDashboardService
        ? service
        : null;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Image ${index + 1} - $uploaderLabel',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (supabaseService != null)
              FutureBuilder<String>(
                future: (service as SupabaseTaskDashboardService)
                    .getEvidenceSignedUrl(evidence.imageStoragePath),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const SizedBox(
                      height: 120,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _EvidenceGeotagPreview(
                        address: evidence.capturedAddress,
                        isResolvingAddress: false,
                        latitude: evidence.latitude ?? 'Not provided',
                        longitude: evidence.longitude ?? 'Not provided',
                        capturedAt: _formatDateTime(evidence.capturedAt),
                        image: Image.network(
                          snapshot.data!,
                          height: 220,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Center(
                            child: Text('Image preview unavailable.'),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.task});

  final String status;
  final TaskRecord task;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return Card(
      color: color.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Current Status',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  status,
                  style: TextStyle(
                    color: color,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Updated: ${_formatDateTime(task.updatedAt)}'),
            if (task.submittedAt?.isNotEmpty == true)
              Text('Submitted: ${_formatDateTime(task.submittedAt)}'),
          ],
        ),
      ),
    );
  }
}

class _InspectorFeedbackCard extends StatelessWidget {
  const _InspectorFeedbackCard({required this.remarks});

  final String remarks;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFF0F6F3),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Inspector Feedback',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(remarks),
          ],
        ),
      ),
    );
  }
}

class _InspectionRemarksCard extends StatelessWidget {
  const _InspectionRemarksCard({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Inspection Remarks',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('inspection-remarks-field'),
              controller: controller,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Add inspection remarks (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlockedCard extends StatelessWidget {
  const _BlockedCard({
    required this.task,
    required this.controller,
    required this.canEdit,
    required this.isBlocked,
    required this.blockingMode,
    required this.feedbackTitle,
    required this.onFeedbackChanged,
    this.onCancelBlocked,
  });

  final TaskRecord task;
  final TextEditingController controller;
  final bool canEdit;
  final bool isBlocked;
  final bool blockingMode;
  final String feedbackTitle;
  final ValueChanged<String> onFeedbackChanged;
  final VoidCallback? onCancelBlocked;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: isBlocked || blockingMode ? const Color(0xFFFFF5E7) : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isBlocked || blockingMode ? 'Reason for blocking' : feedbackTitle,
              style: TextStyle(
                color: isBlocked || blockingMode
                    ? const Color(0xFFA05A00)
                    : const Color(0xFF173B4A),
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            if (!blockingMode && (isBlocked || !canEdit))
              Text(
                task.blockedReason?.isNotEmpty == true
                    ? task.blockedReason!
                    : task.taskFeedback?.isNotEmpty == true
                    ? task.taskFeedback!
                    : 'No reason provided.',
              )
            else
              TextField(
                controller: controller,
                enabled: canEdit,
                maxLines: 3,
                onChanged: onFeedbackChanged,
                decoration: InputDecoration(
                  hintText: blockingMode
                      ? 'Type the reason this task is blocked'
                      : 'Add feedback about the task',
                  border: OutlineInputBorder(),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
            if (blockingMode && onCancelBlocked != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onCancelBlocked,
                  child: const Text('Cancel'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TaskOverviewCard extends StatelessWidget {
  const _TaskOverviewCard({
    required this.task,
    required this.workerNames,
    required this.workerContacts,
    required this.crewLeaderContact,
    required this.crewLeaderName,
    required this.isFieldWorker,
    required this.isInspector,
  });

  final TaskRecord task;
  final List<String> workerNames;
  final List<EmployeeContact> workerContacts;
  final EmployeeContact? crewLeaderContact;
  final String? crewLeaderName;
  final bool isFieldWorker;
  final bool isInspector;

  @override
  Widget build(BuildContext context) {
    final workers = workerContacts.isNotEmpty
        ? workerContacts
        : workerNames.map((name) => EmployeeContact(name: name)).toList();
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _overviewField(
              icon: Icons.location_on_outlined,
              title: 'Address',
              text: task.address,
            ),
            const Divider(height: 24),
            _overviewField(
              icon: Icons.description_outlined,
              title: 'Task description',
              text: task.description,
            ),
            if (workers.isNotEmpty) ...[
              const Divider(height: 24),
              if (isFieldWorker)
                _workerTable(workers)
              else
                _workerNavigationCard(context, workers),
            ],
            if (isFieldWorker || isInspector) ...[
              const SizedBox(height: 12),
              _crewLeaderCard(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _workerNavigationCard(
    BuildContext context,
    List<EmployeeContact> workers,
  ) {
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        leading: const Icon(Icons.groups_outlined, color: Color(0xFF087D68)),
        title: const Text(
          'Assigned field workers',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('${workers.length} assigned'),
        children: [
          for (final worker in workers)
            ListTile(
              title: Text(worker.name),
              subtitle: Text(
                'Municipal ID: ${worker.municipalId?.isNotEmpty == true ? worker.municipalId : 'Not provided'}\n'
                'Phone: ${worker.phone?.isNotEmpty == true ? worker.phone : 'Not provided'}',
              ),
              trailing: IconButton(
                tooltip: 'View ${worker.name} details',
                onPressed: () => _showContactDetails(context, worker),
                icon: const Icon(Icons.info_outline),
              ),
            ),
        ],
      ),
    );
  }

  Widget _workerTable(List<EmployeeContact> workers) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Assigned field workers',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Table(
          columnWidths: const {
            0: FlexColumnWidth(1.7),
            1: FlexColumnWidth(2.5),
          },
          border: TableBorder.all(
            color: const Color(0xFFE5ECEC),
            borderRadius: BorderRadius.circular(10),
          ),
          children: [
            const TableRow(
              decoration: BoxDecoration(color: Color(0xFFF2F7F6)),
              children: [
                _TableCell('Municipal ID', isHeader: true),
                _TableCell('Name', isHeader: true),
              ],
            ),
            for (final worker in workers)
              TableRow(
                children: [
                  _TableCell(
                    worker.municipalId?.isNotEmpty == true
                        ? worker.municipalId!
                        : '—',
                  ),
                  _TableCell(worker.name),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _crewLeaderCard() {
    final leader = crewLeaderContact;
    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFFF2F7F6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Crew Leader',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            _contactLine(
              Icons.person_outline,
              leader?.name ?? crewLeaderName ?? 'Not assigned',
            ),
            _contactLine(Icons.phone_outlined, leader?.phone),
            _contactLine(Icons.badge_outlined, leader?.municipalId),
          ],
        ),
      ),
    );
  }

  Widget _contactLine(IconData icon, String? text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF087D68)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text?.isNotEmpty == true ? text! : 'Not provided'),
          ),
        ],
      ),
    );
  }

  Future<void> _showContactDetails(
    BuildContext context,
    EmployeeContact contact,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(contact.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _contactLine(Icons.phone_outlined, contact.phone),
            _contactLine(Icons.badge_outlined, contact.municipalId),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _overviewField({
    required IconData icon,
    required String title,
    required String? text,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF087D68)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                text?.trim().isNotEmpty == true ? text! : 'Not provided',
                style: const TextStyle(color: Color(0xFF52636B)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell(this.text, {this.isHeader = false});

  final String text;
  final bool isHeader;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: isHeader ? FontWeight.w800 : FontWeight.w500,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _TaskDetailsError extends StatelessWidget {
  const _TaskDetailsError({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Unable to load task details. Please try again.'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

String _normalizeStatus(String? status) =>
    (status ?? '').trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

Color _statusColor(String? status) {
  switch (_normalizeStatus(status)) {
    case 'verified':
    case 'closed':
    case 'completed':
      return const Color(0xFF087D68);
    case 'in_progress':
      return const Color(0xFF1976D2);
    case 'blocked':
      return const Color(0xFFC66A00);
    case 'submitted':
    case 'inspection_pending':
      return const Color(0xFF7B61A8);
    case 'rework':
    case 'rejected':
    case 'cancelled':
      return const Color(0xFFB54747);
    default:
      return const Color(0xFF65737E);
  }
}

String _formatDateTime(String? value) {
  if (value == null || value.trim().isEmpty) return 'Not provided';
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  final local = parsed.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}
