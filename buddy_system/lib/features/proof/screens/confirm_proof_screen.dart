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
      debugPrint('Image compression note: $e');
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
      imageArea = const Center(child: CircularProgressIndicator());
    } else if (kIsWeb == true) {
      imageArea = Center(child: Image.network(finalPath));
    } else {
      imageArea = Center(child: Image.file(File(finalPath)));
    }

    Widget sizeTextWidget = const SizedBox.shrink();
    if (sizeInfo.isNotEmpty) {
      sizeTextWidget = Padding(
        padding: EdgeInsets.all((MediaQuery.sizeOf(context).width) * 0.02),
        child: Text(
          sizeInfo,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
      );
    }

    //multi-buddy selector pag may ibang friends sa list
    Widget buddySelectorWidget = const SizedBox.shrink();
    if (widget.buddyOptions.isNotEmpty) {
      final eligibleOptions = widget.buddyOptions
          .where(
            (b) =>
                b.buddyUuid == widget.currentBuddyUuid ||
                !b.alreadyApprovedToday,
          )
          .toList();
      final allEligibleSelected =
          eligibleOptions.length > 1 &&
          eligibleOptions.every((b) => selectedBuddyIds.contains(b.buddyUuid));

      buddySelectorWidget = Padding(
        padding: EdgeInsets.symmetric(
          horizontal: (MediaQuery.sizeOf(context).width) * 0.04,
          vertical: 6,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Send proof to (${selectedBuddyIds.length} selected):',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (eligibleOptions.length > 1)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () {
                      setState(() {
                        if (allEligibleSelected) {
                          selectedBuddyIds.removeWhere(
                            (id) => id != widget.currentBuddyUuid,
                          );
                        } else {
                          for (final b in eligibleOptions) {
                            if (!selectedBuddyIds.contains(b.buddyUuid)) {
                              selectedBuddyIds.add(b.buddyUuid);
                            }
                          }
                        }
                      });
                    },
                    child: Text(
                      allEligibleSelected ? 'Deselect All' : 'Select All',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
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
                  chipLabel = '${buddy.buddyName} (Locked)';
                }

                //disable chip pag current chat o pag pending/approved na today yung task sa buddy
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
      appBar: AppBar(title: const Text('Confirm Proof Photo')),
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
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () {
                      retakePhoto();
                    },
                    child: const Text('Retake'),
                  ),
                ),
                SizedBox(width: (MediaQuery.sizeOf(context).width) * 0.03),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed:
                        selectedBuddyIds.isEmpty &&
                            widget.buddyOptions.isNotEmpty
                        ? null
                        : () {
                            sendProofToChat(finalPath);
                          },
                    child: Text(
                      sendButtonLabel,
                      style: const TextStyle(color: Colors.white),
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