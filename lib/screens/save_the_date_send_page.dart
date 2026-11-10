import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tiketi_mkononi/models/event.dart';
import 'package:tiketi_mkononi/models/pledge.dart';
import 'package:url_launcher/url_launcher.dart';

class SaveTheDateSendPage extends StatefulWidget {
  final Pledge pledge;
  final Event event;
  final Uint8List imageBytes;

  const SaveTheDateSendPage({
    super.key,
    required this.pledge,
    required this.event,
    required this.imageBytes,
  });

  @override
  State<SaveTheDateSendPage> createState() => _SaveTheDateSendPageState();
}

class _SaveTheDateSendPageState extends State<SaveTheDateSendPage> {
  bool _isSharing = false;

  /// Writes the in-memory bytes to a temp file so we can share them.
  Future<String> _writeTempImage() async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/save_the_date_${widget.event.id}_${widget.pledge.id}.jpg',
    );
    await file.writeAsBytes(widget.imageBytes, flush: true);
    return file.path;
  }

  Future<void> _sendSaveTheDate() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);

    try {
      await Clipboard.setData(ClipboardData(text: widget.pledge.phoneNumber));

      final filePath = await _writeTempImage(); 

      final text = "Habari ${widget.pledge.fullName},\n\n"
          "${widget.event.familyName} inayo furaha kukujulisha kuwa "
          "tunatarajia kufanya ${widget.event.name} tarehe ${widget.event.date}.\n"
          "Tafadhali hifadhi tarehe hii. Tutakutumia maelezo zaidi hivi karibuni.\n\n"
          "Karibu sana!";

      await Share.shareXFiles(
        [XFile(filePath)],
        text: text,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error sharing image: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _launchPhoneCall(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    try {
      await launchUrl(launchUri);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not launch phone app')),
        );
      }
    }
  }

  String _formatDate(String date) {
    try {
      final dt = DateTime.parse(date);
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return date;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLarge = MediaQuery.of(context).size.width > 768;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Send Save The Date'),
        backgroundColor: const Color.fromARGB(255, 240, 244, 247),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: isLarge ? 32 : 24,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isLarge ? 700 : double.infinity),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: EdgeInsets.all(isLarge ? 32 : 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ----- Preview of the picked image -----
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        widget.imageBytes,
                        fit: BoxFit.contain,
                        height: isLarge ? 400 : 260,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ----- Recipient / event info -----
                    Text(
                      widget.event.name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: isLarge ? 24 : 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'To: ${widget.pledge.fullName}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: isLarge ? 18 : 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.pledge.phoneNumber,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: isLarge ? 16 : 14,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.calendar_today, size: 16),
                        const SizedBox(width: 8),
                        Text(_formatDate(widget.event.date)),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ----- Actions -----
                    ElevatedButton.icon(
                      onPressed: _isSharing ? null : _sendSaveTheDate,
                      icon: _isSharing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send),
                      label: Text(_isSharing ? 'Sharing...' : 'Send Save The Date'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green[700],
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _launchPhoneCall(widget.pledge.phoneNumber),
                      icon: const Icon(Icons.phone),
                      label: const Text('Call Recipient'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}