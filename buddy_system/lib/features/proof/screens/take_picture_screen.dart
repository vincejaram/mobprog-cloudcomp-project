import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'confirm_proof_screen.dart';

class TakePictureScreen extends StatefulWidget {
  final CameraDescription camera;
  final List<ProofBuddyOption> buddyOptions;
  final String? currentBuddyUuid;
  final String initialCaption;

  const TakePictureScreen({
    super.key,
    required this.camera,
    this.buddyOptions = const [],
    this.currentBuddyUuid,
    this.initialCaption = '',
  });

  @override
  TakePictureScreenState createState() => TakePictureScreenState();
}

class TakePictureScreenState extends State<TakePictureScreen> {
  CameraController? _controller;
  Future<void>? _initializeControllerFuture;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    startCamera();
  }

  Future<void> startCamera() async {
    if (_controller != null) {
      await _controller!.dispose();
    }

    final newController = CameraController(
      widget.camera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    if (!mounted) return;
    setState(() {
      _controller = newController;
      _initializeControllerFuture = newController.initialize();
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  // Capture photo and go straight to ConfirmProofScreen (which has Retake + proof message input)
  Future<void> captureAndConfirm() async {
    if (_isCapturing || _controller == null) return;
    setState(() => _isCapturing = true);

    try {
      await _initializeControllerFuture;
      final image = await _controller!.takePicture();

      if (!mounted) return;

      final result = await Navigator.of(context).push<dynamic>(
        MaterialPageRoute(
          builder: (context) => ConfirmProofScreen(
            imagePath: image.path,
            buddyOptions: widget.buddyOptions,
            currentBuddyUuid: widget.currentBuddyUuid,
            initialCaption: widget.initialCaption,
          ),
        ),
      );

      if (!mounted) return;

      if (result != null) {
        Navigator.of(context).pop(result);
      } else {
        // User tapped Retake or Back on ConfirmProofScreen -> stay on live camera
        setState(() => _isCapturing = false);
      }
    } catch (e) {
      debugPrint('Capture error: $e');
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Capture Task Proof'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          final isReady =
              snapshot.connectionState == ConnectionState.done &&
              _controller != null &&
              _controller!.value.isInitialized;

          if (isReady) {
            return Center(child: CameraPreview(_controller!));
          }
          return const Center(child: CircularProgressIndicator());
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(MediaQuery.sizeOf(context).width * 0.04),
          child: FloatingActionButton.large(
            onPressed: _isCapturing ? null : captureAndConfirm,
            backgroundColor: Colors.deepOrange,
            child: _isCapturing
                ? const CircularProgressIndicator(color: Colors.white)
                : const Icon(Icons.camera_alt, color: Colors.white),
          ),
        ),
      ),
    );
  }
}