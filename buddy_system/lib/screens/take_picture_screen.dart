import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

class TakePictureScreen extends StatefulWidget {
  final CameraDescription camera;

  const TakePictureScreen({super.key, required this.camera});

  @override
  State<TakePictureScreen> createState() => _TakePictureScreenState();
}

class _TakePictureScreenState extends State<TakePictureScreen> {
  late CameraController _controller;
  late Future<void> _initializeControllerFuture;
  String? _capturedImagePath;

  @override
  void initState() {
    super.initState();
    _controller = CameraController(
      widget.camera,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    _initializeControllerFuture = _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _capturePhoto() async {
    try {
      await _initializeControllerFuture;
      final image = await _controller.takePicture();
      if (!mounted) return;
      setState(() => _capturedImagePath = image.path);
    } catch (e) {
      debugPrint('Camera error: $e');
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
      body: _capturedImagePath == null
          ? FutureBuilder<void>(
              future: _initializeControllerFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.done) {
                  return Center(child: CameraPreview(_controller));
                }
                return const Center(child: CircularProgressIndicator());
              },
            )
          : Center(child: Image.file(File(_capturedImagePath!))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: _capturedImagePath == null
              ? FloatingActionButton.large(
                  onPressed: _capturePhoto,
                  backgroundColor: Colors.deepOrange,
                  child: const Icon(Icons.camera_alt, color: Colors.white),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _capturedImagePath = null),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retake'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepOrange,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(context, _capturedImagePath),
                      icon: const Icon(Icons.check),
                      label: const Text('Use Proof'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}