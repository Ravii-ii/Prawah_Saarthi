import 'dart:async';

import 'package:flutter/material.dart';

import '../models/task_dashboard_data.dart';
import '../services/task_dashboard_service.dart';

class TaskDetailsPage extends StatefulWidget {
  const TaskDetailsPage({
    super.key,
    required this.taskId,
    required this.taskDashboardService,
  });

  final String taskId;
  final TaskDashboardService taskDashboardService;

  @override
  State<TaskDetailsPage> createState() => _TaskDetailsPageState();
}

class _TaskDetailsPageState extends State<TaskDetailsPage> {
  TaskRecord? _task;
  Object? _loadError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTask());
  }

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
        _isLoading = false;
      });
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'task details',
        ),
      );
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _task?.title?.trim();
    return Scaffold(
      appBar: AppBar(
        title: Text(title?.isNotEmpty == true ? title! : 'Task details'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? _TaskDetailsError(onRetry: _loadTask)
          : _task == null
          ? const Center(child: Text('Task details are unavailable.'))
          : _TaskDetailsContent(task: _task!),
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

class _TaskDetailsContent extends StatelessWidget {
  const _TaskDetailsContent({required this.task});

  final TaskRecord task;

  @override
  Widget build(BuildContext context) {
    final fields = <(String, String?)>[
      ('Task ID', task.taskId),
      ('Title', task.title),
      ('Description', task.description),
      ('Case ID', task.caseId),
      ('Department', task.department),
      ('Service type', task.serviceType),
      ('Task type', task.taskType),
      ('Address', task.address),
      ('Latitude', task.latitude),
      ('Longitude', task.longitude),
      ('Asset ID', task.assetId),
      ('Priority', task.priority),
      ('Due date', task.dueDate ?? task.dueAt),
      ('Status', task.status),
      ('Created by', task.createdBy),
      ('Assigned crew leader ID', task.assignedCrewLeaderId),
      ('Assigned inspector ID', task.assignedInspectorId),
      ('Instructions', task.instructions),
      ('Task template ID', task.taskTemplateId),
      ('Template version', task.templateVersion),
      ('Rejection reason', task.rejectionReason),
      ('Cancellation reason', task.cancellationReason),
      ('Created at', task.createdAt),
      ('Updated at', task.updatedAt),
      ('Version', task.version),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        for (final (label, value) in fields)
          _TaskDetailField(label: label, value: value),
      ],
    );
  }
}

class _TaskDetailField extends StatelessWidget {
  const _TaskDetailField({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5ECEC)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF65737E),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value?.isNotEmpty == true ? value! : 'Not provided',
              style: const TextStyle(color: Color(0xFF173B4A), fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
