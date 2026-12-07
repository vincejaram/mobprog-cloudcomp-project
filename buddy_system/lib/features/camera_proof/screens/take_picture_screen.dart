import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'confirm_proof_screen.dart';

class TakePictureScreen extends StatefulWidget {
  final CameraDescription camera;

  const TakePictureScreen({super.key, required this.camera});

  @override
  TakePictureScreenState createState() => TakePictureScreenState();
}

class TakePictureScreenState extends State<TakePictureScreen> {
  CameraController? _controller;
  Future<void>? _initializeControllerFuture;
  XFile? capturedImage;

  @override
  void initState() {
    super.initState();
    startCamera();
  }

  Future<void> startCamera() async {
    if (_controller != null) {
      await _controller!.dispose();
    }

    CameraController newController = CameraController(
      widget.camera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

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

  Future<void> capturePhoto() async {
    try {
      await _initializeControllerFuture;
      final image = await _controller!.takePicture();

      if (!mounted) return;

      setState(() {
        capturedImage = image;
      });
    } catch (e) {
      print(e);
    }
  }

  Future<void> retakePhoto() async {
    setState(() {
      capturedImage = null;
    });
    await startCamera();
  }

  Future<void> goToConfirmScreen() async {
    if (capturedImage == null) return;

    final resultPath = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ConfirmProofScreen(
          imagePath: capturedImage!.path,
        ),
      ),
    );

    if (!mounted) return;

    if (resultPath != null) {
      Navigator.pop(context, resultPath);
    } else {
      await retakePhoto();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget previewWidget;
    Widget bottomBarWidget;

    if (capturedImage == null) {
      previewWidget = FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              _controller != null &&
              _controller!.value.isInitialized) {
            return Center(child: CameraPreview(_controller!));
          } else {
            return const Center(child: CircularProgressIndicator());
          }
        },
      );

      bottomBarWidget = FloatingActionButton.large(
        onPressed: () {
          capturePhoto();
        },
        backgroundColor: Colors.deepOrange,
        child: const Icon(Icons.camera_alt, color: Colors.white),
      );
    } else {
      if (kIsWeb) {
        previewWidget = Center(child: Image.network(capturedImage!.path));
      } else {
        previewWidget = Center(child: Image.file(File(capturedImage!.path)));
      }

      bottomBarWidget = Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white),
                minimumSize: const Size(0, 48),
              ),
              onPressed: () {
                retakePhoto();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Retake'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
              ),
              onPressed: () {
                goToConfirmScreen();
              },
              icon: const Icon(Icons.check),
              label: const Text('Use Proof'),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Capture Task Proof'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: previewWidget,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: bottomBarWidget,
        ),
      ),
    );
  }
}