import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'prawah_navigation.dart';

class PhotoCapturePage extends StatefulWidget {
  const PhotoCapturePage({
    super.key,
    required this.camera,
    required this.title,
    this.navigationDrawer,
  });

  final CameraDescription camera;
  final String title;
  final Widget? navigationDrawer;

  @override
  State<PhotoCapturePage> createState() => _PhotoCapturePageState();
}

class _PhotoCapturePageState extends State<PhotoCapturePage>
    with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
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
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF4F8F8),
      appBar: PrawahAppBar(
        floating: true,
        onBackPressed: () => Navigator.of(context).maybePop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.navigationDrawer,
      body: ColoredBox(
        color: Colors.black,
        child: _isInitializing
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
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
                  Positioned(
                    top: 16,
                    left: 16,
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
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
      ),
    );
  }
}
