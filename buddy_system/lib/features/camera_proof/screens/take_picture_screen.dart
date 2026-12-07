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
  // dito naka-save yung pic pag nag-take na ng pic, null pa pag live preview
  XFile? capturedImage;

  @override
  void initState() {
    super.initState();
    startCamera();
  }

  //setup ng camera controller then initialize lang
  Future<void> startCamera() async {
    if (_controller != null){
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

  //kuha pic pag cinlick capture button
  void capturePhoto() async {
    try {
      await _initializeControllerFuture;
      var image = await _controller!.takePicture();

      if (mounted == false) return;

      setState(() {
        capturedImage = image;
      });
    } catch (e) {
      print(e);
    }
  }

  //reset capturedImage para bumalik sa live camera preview
  Future<void> retakePhoto() async {
    setState(() {
      capturedImage = null;
    });
    await startCamera();
  }

  //punta  confirm proof screen para i-compress bago ibalik sa chat
  void goToConfirmScreen() async {
    if (capturedImage == null) {
      return;
    }

    var resultPath = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ConfirmProofScreen(
          imagePath: capturedImage!.path,
        ),
      ),
    );

    if (mounted == false) return;

    //pag may binalik na path, pass to chat screen, or else retake
    if (resultPath != null){
      Navigator.of(context).pop(resultPath);
    } else {
      await retakePhoto();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget previewWidget;
    Widget bottomBarWidget;

    //pag wala pang pic, live preview + capture button muna
    if (capturedImage == null) {
      previewWidget = FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          bool isReady = false;
          if (snapshot.connectionState == ConnectionState.done && _controller != null){
            if (_controller!.value.isInitialized == true) {
              isReady = true;
            }
          }

          if (isReady == true) {
            return Center(child: CameraPreview(_controller!));
          } else {
            return Center(child: CircularProgressIndicator());
          }
        },
      );

      bottomBarWidget = FloatingActionButton.large(
        onPressed: () {
          capturePhoto();
        },
        backgroundColor: Colors.deepOrange,
        child: Icon(Icons.camera_alt, color: Colors.white),
      );
    } else {
      //pag may captured pic na, show lang nng preview tas retake/use proof buttons
      if (kIsWeb == true) {
        previewWidget = Center(child: Image.network(capturedImage!.path));
      } else {
        previewWidget = Center(child: Image.file(File(capturedImage!.path)));
      }

      //expanded + minimumSize 0 din dito kasi nga nag-fi-freeze dati after mag-take ng pic
      bottomBarWidget = Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white),
                minimumSize: Size(0, 48),
              ),
              onPressed: () {
                retakePhoto();
              },
              icon: Icon(Icons.refresh),
              label: Text('Retake'),
            ),
          ),
          SizedBox(width: (MediaQuery.sizeOf(context).width)*0.03),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
                minimumSize: Size(0, 48),
              ),
              onPressed: () {
                goToConfirmScreen();
              },
              icon: Icon(Icons.check),
              label: Text('Use Proof'),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('Capture Task Proof'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: previewWidget,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.all((MediaQuery.sizeOf(context).width)*0.04),
          child: bottomBarWidget,
        ),
      ),
    );
  }
}