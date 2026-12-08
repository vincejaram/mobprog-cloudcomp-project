import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

// class for list ng pwede pag-sendan ng proof
class ProofBuddyOption {
  final String buddyUuid;
  final String buddyName;
  final bool alreadyApprovedToday;

  ProofBuddyOption({
    required this.buddyUuid,
    required this.buddyName,
    this.alreadyApprovedToday = false,
  });
}

//result returned pag may nag-select multiple buddies
class ConfirmProofResult {
  final String imagePath;
  final List<String> selectedBuddyUuids;
  final String caption;

  ConfirmProofResult({
    required this.imagePath,
    required this.selectedBuddyUuids,
    this.caption = '',
  });
}

class ConfirmProofScreen extends StatefulWidget {
  final String imagePath;
  final List<ProofBuddyOption> buddyOptions;
  final String? currentBuddyUuid;
  final String initialCaption;

  const ConfirmProofScreen({
    super.key,
    required this.imagePath,
    this.buddyOptions = const [],
    this.currentBuddyUuid,
    this.initialCaption = '',
  });

  @override
  State<ConfirmProofScreen> createState() => _ConfirmProofScreenState();
}

class _ConfirmProofScreenState extends State<ConfirmProofScreen> {
  //flag lang when compressing para di pa pwede i-send ganons
  bool isCompressing = false;
  String? compressedPath;
  var sizeInfo = '';

  //list ng selected buddy uuids (default kasama current chat buddy)
  List<String> selectedBuddyIds = [];
  late final TextEditingController _captionController;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.initialCaption);
    if (widget.currentBuddyUuid != null && widget.currentBuddyUuid!.isNotEmpty) {
      selectedBuddyIds.add(widget.currentBuddyUuid!);
    } else if (widget.buddyOptions.isNotEmpty) {
      //pag galing sa send to all, pre-select lahat ng di pa approved today
      for (final b in widget.buddyOptions) {
        if (!b.alreadyApprovedToday) {
          selectedBuddyIds.add(b.buddyUuid);
        }
      }
    }
    compressImage();
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  //compress muna yung pic before upload para di masyadong mabigat since 4.5mb lang limit acc to emman
  void compressImage() async {
    setState(() {
      isCompressing = true;
    });

    //pag sa web/chrome nag-test, skip compress na kasi blob url lang gamit. test lang naman i2
    if (kIsWeb == true) {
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
      var targetPath =
          '${tempDir.path}/proof_${DateTime.now().millisecondsSinceEpoch}.jpg';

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
          sizeInfo =
              'Original: ${oldKb.toStringAsFixed(1)} KB  ->  Compressed: ${newKb.toStringAsFixed(1)} KB';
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
    if (isCompressing == false) {
      final finalCaption = _captionController.text.trim();
      Navigator.of(context).pop(
        ConfirmProofResult(
          imagePath: pathToSend,
          selectedBuddyUuids: selectedBuddyIds,
          caption: finalCaption,
        ),
      );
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
    } else if (kIsWeb == true) {
      imageArea = Center(child: Image.network(finalPath));
    } else {
      imageArea = Center(child: Image.file(File(finalPath)));
    }

    Widget sizeTextWidget = SizedBox.shrink();
    if (sizeInfo.isNotEmpty) {
      sizeTextWidget = Padding(
        padding: EdgeInsets.all((MediaQuery.sizeOf(context).width) * 0.02),
        child: Text(
          sizeInfo,
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      );
    }

    //NEW COMMENT multi-buddy selector chips pag may ibang friends sa list
    Widget buddySelectorWidget = SizedBox.shrink();
    if (widget.buddyOptions.isNotEmpty) {
      buddySelectorWidget = Padding(
        padding: EdgeInsets.symmetric(
          horizontal: (MediaQuery.sizeOf(context).width) * 0.04,
          vertical: 6,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Send proof to (${selectedBuddyIds.length} selected):',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: widget.buddyOptions.map((buddy) {
                bool isCurrentChat = buddy.buddyUuid == widget.currentBuddyUuid;
                bool isSelected = selectedBuddyIds.contains(buddy.buddyUuid);

                var chipLabel = buddy.buddyName;
                if (isCurrentChat) {
                  chipLabel = '${buddy.buddyName} (Current)';
                } else if (buddy.alreadyApprovedToday) {
                  chipLabel = '${buddy.buddyName} (Approved)';
                }

                //NEW COMMENT disable chip pag current chat o pag approved na today yung task sa buddy na yun
                bool canToggle = true;
                if (isCurrentChat || buddy.alreadyApprovedToday) {
                  canToggle = false;
                }

                return FilterChip(
                  label: Text(chipLabel),
                  selected: isSelected,
                  onSelected: canToggle
                      ? (checked) {
                          setState(() {
                            if (checked) {
                              selectedBuddyIds.add(buddy.buddyUuid);
                            } else {
                              selectedBuddyIds.remove(buddy.buddyUuid);
                            }
                          });
                        }
                      : null,
                );
              }).toList(),
            ),
          ],
        ),
      );
    }

    var sendButtonLabel = 'Send Proof';
    if (selectedBuddyIds.length > 1) {
      sendButtonLabel = 'Send to ${selectedBuddyIds.length} Chats';
    }

    return Scaffold(
      appBar: AppBar(title: Text('Confirm Proof Photo')),
      body: Column(
        children: [
          Expanded(
            child: imageArea,
          ),
          sizeTextWidget,
          //editable proof message input before i-send
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: (MediaQuery.sizeOf(context).width) * 0.04,
              vertical: 6,
            ),
            child: TextField(
              controller: _captionController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Proof message',
                hintText: 'Add a note with your proof...',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
            ),
          ),
          buddySelectorWidget,
          Padding(
            padding: EdgeInsets.all((MediaQuery.sizeOf(context).width) * 0.04),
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
                SizedBox(width: (MediaQuery.sizeOf(context).width) * 0.03),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      minimumSize: Size(0, 48),
                    ),
                    onPressed: selectedBuddyIds.isEmpty && widget.buddyOptions.isNotEmpty
                        ? null
                        : () {
                            sendProofToChat(finalPath);
                          },
                    child: Text(
                      sendButtonLabel,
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