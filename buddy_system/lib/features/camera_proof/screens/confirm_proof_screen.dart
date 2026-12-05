import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

class ConfirmProofScreen extends StatefulWidget {
  final String imagePath;

  const ConfirmProofScreen({super.key, required this.imagePath});

  @override
  State<ConfirmProofScreen> createState() => _ConfirmProofScreenState();
}

class _ConfirmProofScreenState extends State<ConfirmProofScreen> {
  bool isCompressing = false;
  String? compressedPath;
  String sizeInfo = '';

  @override
  void initState() {
    super.initState();
    compressImage();
  }

  Future<void> compressImage() async {
    setState(() {
      isCompressing = true;
    });

    if (kIsWeb) {
      setState(() {
        compressedPath = widget.imagePath;
        sizeInfo = 'Web Preview Mode';
        isCompressing = false;
      });
      return;
    }

    try {
      File originalFile = File(widget.imagePath);
      int originalBytes = await originalFile.length();

      final tempDir = await getTemporaryDirectory();
      String targetPath =
          '${tempDir.path}/proof_${DateTime.now().millisecondsSinceEpoch}.jpg';

      XFile? result = await FlutterImageCompress.compressAndGetFile(
        widget.imagePath,
        targetPath,
        quality: 50,
        minWidth: 800,
        minHeight: 800,
      );

      if (result != null) {
        int newBytes = await result.length();
        double oldKb = originalBytes / 1024;
        double newKb = newBytes / 1024;

        setState(() {
          compressedPath = result.path;
          sizeInfo =
              'Original: ${oldKb.toStringAsFixed(1)} KB  ->  Compressed: ${newKb.toStringAsFixed(1)} KB';
          isCompressing = false;
        });
      }
    } catch (e) {
      print(e);
      setState(() {
        compressedPath = widget.imagePath;
        isCompressing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    String finalPath = widget.imagePath;
    if (compressedPath != null) {
      finalPath = compressedPath!;
    }

    Widget imageArea;
    if (isCompressing == true) {
      imageArea = const Center(child: CircularProgressIndicator());
    } else {
      if (kIsWeb) {
        imageArea = Center(child: Image.network(finalPath));
      } else {
        imageArea = Center(child: Image.file(File(finalPath)));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Confirm Proof Photo')),
      body: Column(
        children: [
          Expanded(
            child: imageArea,
          ),
          if (sizeInfo.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text(
                sizeInfo,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () {
                      Navigator.pop(context, null);
                    },
                    child: const Text('Retake'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () {
                      if (isCompressing == false) {
                        Navigator.pop(context, finalPath);
                      }
                    },
                    child: const Text(
                      'Send to Chat',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}