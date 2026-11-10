import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiketi_mkononi/models/event.dart';
import 'package:tiketi_mkononi/models/pledge.dart';
import 'package:tiketi_mkononi/screens/save_the_date_send_page.dart';
import 'package:url_launcher/url_launcher.dart';

class SendEventSaveTheDatePage extends StatefulWidget {
  final Event event;

  const SendEventSaveTheDatePage({super.key, required this.event});

  @override
  State<SendEventSaveTheDatePage> createState() =>
      _SendEventSaveTheDatePageState();
}

class _SendEventSaveTheDatePageState extends State<SendEventSaveTheDatePage> {
  List<Pledge> pledgesList = [];
  List<Pledge> pledgesList2 = [];
  bool _isSearchBarVisible = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  /// Persisted image bytes from SaveTheDatePage
  Uint8List? _persistedImageBytes;

  @override
  void initState() {
    super.initState();
    _loadPersistedImage();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPersistedImage() async {
    final prefs = await SharedPreferences.getInstance();
    final b64 = prefs.getString('std_image_${widget.event.id}');
    if (b64 != null && b64.isNotEmpty) {
      try {
        setState(() => _persistedImageBytes = base64Decode(b64));
      } catch (_) {}
    }
  }

  // ------------------------------------------------------------------
  //  Excel loader (replaces fetchPledges)
  // ------------------------------------------------------------------
  Future<void> loadExcelDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
      );

      if (result == null || result.files.isEmpty) return;

      // Read bytes (works on web + mobile/desktop)
      final platformFile = result.files.first;
      Uint8List bytes;
      if (kIsWeb) {
        final raw = platformFile.bytes;
        if (raw == null) {
          _showSnackBar('Could not read the selected file.');
          return;
        }
        bytes = raw;
      } else {
        final filePath = platformFile.path;
        if (filePath == null) {
          _showSnackBar('Could not read the selected file.');
          return;
        }
        bytes = await File(filePath).readAsBytes();
      }

      final excel = Excel.decodeBytes(bytes);

      final sheet = excel.tables[excel.tables.keys.first];
      if (sheet == null) {
        _showSnackBar('No sheet found in the Excel file');
        return;
      }

      final pledges = <Pledge>[];

      // Detect header columns
      int nameColIndex = -1;
      int phoneColIndex = -1;

      if (sheet.rows.isNotEmpty) {
        final headerRow = sheet.rows.first;
        for (int i = 0; i < headerRow.length; i++) {
          final cellValue =
              headerRow[i]?.value?.toString().toLowerCase() ?? '';
          if (cellValue.contains('full_name') ||
              cellValue == 'full name' ||
              cellValue == 'name') {
            nameColIndex = i;
          } else if (cellValue.contains('phone_number') ||
              cellValue == 'phone number' ||
              cellValue == 'phone') {
            phoneColIndex = i;
          }
        }
      }

      // Fallback: first col = name, second col = phone
      if (nameColIndex == -1) nameColIndex = 0;
      if (phoneColIndex == -1) phoneColIndex = 1;

      for (int i = 1; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];

        String fullName = '';
        String phoneNumber = '';

        if (nameColIndex < row.length) {
          fullName = row[nameColIndex]?.value?.toString().trim() ?? '';
        }
        if (phoneColIndex < row.length) {
          phoneNumber = row[phoneColIndex]?.value?.toString().trim() ?? '';
        }

        if (fullName.isNotEmpty && phoneNumber.isNotEmpty) {
          pledges.add(Pledge(
            id: 0,
            eventId: widget.event.id,
            fullName: fullName,
            phoneNumber: phoneNumber,
            amount: 0.0,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ));
        }
      }

      if (pledges.isEmpty) {
        _showSnackBar('No valid rows found in the Excel file');
        return;
      }

      setState(() {
        pledgesList = pledges;
        pledgesList2 = List.from(pledges);
      });

      _showSnackBar('Loaded ${pledges.length} recipients successfully');
    } catch (e) {
      _showSnackBar('Error loading Excel file: $e');
    }
  }

  void _onSearchChanged() {
    setState(() => _searchQuery = _searchController.text);
    pledgesList = _filterPledges(pledgesList2);
  }

  List<Pledge> _filterPledges(List<Pledge> pledges) {
    if (_searchQuery.isEmpty) return pledges;
    return pledges
        .where((p) =>
            p.fullName.toLowerCase().contains(_searchQuery.toLowerCase()))
        .toList();
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  // ------------------------------------------------------------------
  //  UI
  // ------------------------------------------------------------------
  Widget _buildSearchBar(bool isLargeScreen) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: 8,
        horizontal: isLargeScreen ? 200 : 0,
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: colorScheme.surface.withOpacity(0.9),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 12,
              spreadRadius: 1,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search recipients...',
            border: InputBorder.none,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Icon(Icons.search_rounded,
                  size: isLargeScreen ? 24 : 20,
                  color: Colors.orange[800]),
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      _onSearchChanged();
                      FocusScope.of(context).unfocus();
                    },
                  )
                : null,
            contentPadding: EdgeInsets.symmetric(
              vertical: isLargeScreen ? 18 : 14,
              horizontal: 16,
            ),
            isDense: true,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.people_outline,
              size: 48, color: Colors.orange.withOpacity(0.5)),
          const SizedBox(height: 16),
          const Text('No recipients loaded',
              style: TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text(
            'Load an Excel file to get started.',
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: loadExcelDocument,
            icon: const Icon(Icons.upload_file),
            label: const Text('Load Excel File'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange[800],
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPledgeList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: pledgesList.length,
      itemBuilder: (context, index) {
        return SaveTheDateCard(
          pledge: pledgesList[index],
          event: widget.event,
          imageBytes: _persistedImageBytes,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLargeScreen = MediaQuery.of(context).size.width > 768;

    return Scaffold(
      appBar: AppBar(
        title: _isSearchBarVisible
            ? _buildSearchBar(isLargeScreen)
            : const Text('Request Save The Date'),
        backgroundColor: const Color.fromARGB(255, 240, 244, 247),
        actions: [
          IconButton(
            icon: Icon(Icons.search, color: Colors.orange[800]),
            onPressed: () {
              setState(() {
                _isSearchBarVisible = !_isSearchBarVisible;
                _searchController.clear();
                _onSearchChanged();
              });
            },
          ),
          IconButton(
            icon: Icon(Icons.upload_file, color: Colors.orange[800]),
            onPressed: loadExcelDocument,
            tooltip: 'Load Excel File',
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: pledgesList.isEmpty ? _buildEmptyState() : _buildPledgeList(),
    );
  }
}

// ----------------------------------------------------------------------
//  Card widget
// ----------------------------------------------------------------------
class SaveTheDateCard extends StatelessWidget {
  final Pledge pledge;
  final Event event;
  final Uint8List? imageBytes;

  const SaveTheDateCard({
    super.key,
    required this.pledge,
    required this.event,
    this.imageBytes,
  });

  Future<void> _launchPhoneCall(BuildContext context, String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not launch phone app')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.orange.withOpacity(0.3), width: 1.5),
      ),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child:
                      Icon(Icons.person, color: Colors.orange[800], size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    pledge.fullName,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[800],
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _launchPhoneCall(context, pledge.phoneNumber),
              child: Row(
                children: [
                  Icon(Icons.phone, size: 16, color: Colors.orange[700]),
                  const SizedBox(width: 8),
                  Text('Phone: ',
                      style:
                          TextStyle(fontSize: 14, color: Colors.grey[600])),
                  Expanded(
                    child: Text(
                      pledge.phoneNumber,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.blue[700],
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (imageBytes == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'No Save The Date image selected. Please pick one in the Send One tab first.',
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => SaveTheDateSendPage(
                        pledge: pledge,
                        event: event,
                        imageBytes: imageBytes!,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.send, size: 20),
                label: const Text('Send Save The Date'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green[700],
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}