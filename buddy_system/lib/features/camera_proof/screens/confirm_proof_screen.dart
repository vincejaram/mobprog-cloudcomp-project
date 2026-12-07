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
  //flag lang when compressing para di pa pwede i-send ganons
  bool isCompressing = false;
  String? compressedPath;
  var sizeInfo = '';

  @override
  void initState() {
    super.initState();
    compressImage();
  }

  //compress muna yung pic before upload para di masyadong mabigat since 4.5mb lang limit acc to emman
  void compressImage() async {
    setState(() {
      isCompressing = true;
    });

    //pag sa web/chrome nag-test, skip compress na kasi blob url lang gamit. test lang naman i2
    if (kIsWeb == true){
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

      var tempDir = await getTemporaryDirectory();
      var targetPath = '${tempDir.path}/proof_${DateTime.now().millisecondsSinceEpoch}.jpg';

      //baba quality to 50 para mabilis ma-send sa aws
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
          sizeInfo = 'Original: ${oldKb.toStringAsFixed(1)} KB  ->  Compressed: ${newKb.toStringAsFixed(1)} KB';
          isCompressing = false;
        });
      }
    } catch (e) {
      print(e);
      //pag nag-error sa compress, original path na lang gagamitin
      setState(() {
        compressedPath = widget.imagePath;
        isCompressing = false;
      });
    }
  }

  void retakePhoto() {
    Navigator.of(context).pop(null);
  }

  //balik chat screen w/ final path pag tapos na mag-compress
  void sendProofToChat(String pathToSend) {
    if (isCompressing == false){
      Navigator.of(context).pop(pathToSend);
    }
  }

  @override
  Widget build(BuildContext context) {
    //fallback sa original imagePath pag null pa yung compressedPath
    var finalPath = widget.imagePath;
    if (compressedPath != null) {
      finalPath = compressedPath!;
    }

    //fixed para di agad i-evaluate yung Image.file sa labas ng if/else kasi nagka-crash before sa chrome web
    Widget imageArea;
    if (isCompressing == true) {
      imageArea = Center(child: CircularProgressIndicator());
    } else if (kIsWeb == true){
      imageArea = Center(child: Image.network(finalPath));
    } else {
      imageArea = Center(child: Image.file(File(finalPath)));
    }

    Widget sizeTextWidget = SizedBox.shrink();
    if (sizeInfo.isNotEmpty) {
      sizeTextWidget = Padding(
        padding: EdgeInsets.all((MediaQuery.sizeOf(context).width)*0.02),
        child: Text(
          sizeInfo,
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Confirm Proof Photo')),
      body: Column(
        children: [
          Expanded(
            child: imageArea,
          ),
          sizeTextWidget,
          Padding(
            padding: EdgeInsets.all((MediaQuery.sizeOf(context).width)*0.04),
            child: Row(
              children: [
                //nag-fi-freeze dati kasi double.infinity yung width sa theme so expanded + minimumSize 0 na lang
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: Size(0, 48),
                    ),
                    onPressed: () {
                      retakePhoto();
                    },
                    child: Text('Retake'),
                  ),
                ),
                SizedBox(width: (MediaQuery.sizeOf(context).width)*0.03),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      minimumSize: Size(0, 48),
                    ),
                    onPressed: () {
                      sendProofToChat(finalPath);
                    },
                    child: Text(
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