import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiketi_mkononi/env.dart';
import 'package:tiketi_mkononi/models/event.dart';
import 'package:tiketi_mkononi/screens/send_event_save_the_date_page.dart';
import 'package:tiketi_mkononi/services/storage_service.dart';
import 'package:file_picker/file_picker.dart';

class SaveTheDatePage extends StatefulWidget {
  final Event event;

  const SaveTheDatePage({super.key, required this.event});

  @override
  State<SaveTheDatePage> createState() => _SaveTheDatePageState();
}

class _SaveTheDatePageState extends State<SaveTheDatePage> {
  int userId = 0;
  String role = "";
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _isLoading = false;

  // ---- Image picker state (this is what was missing / undefined) ----
  final GlobalKey _imagePickerKey = GlobalKey();
  XFile? _eventImage;
  Uint8List? _webImageBytes;
  String? fileType;

  final _fullNameController = TextEditingController();
  final _phoneNumberController = TextEditingController();

  late final StorageService _storageService;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.event.name;
    _initializeServices();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _fullNameController.dispose();
    _phoneNumberController.dispose();
    super.dispose();
  }

  Future<void> _initializeServices() async {
    final prefs = await SharedPreferences.getInstance();
    _storageService = StorageService(prefs);
    _loadUserProfile();

    // Restore previously picked image (if any) so it survives navigation
    final savedBase64 = prefs.getString('std_image_${widget.event.id}');
    if (savedBase64 != null && savedBase64.isNotEmpty) {
      try {
        setState(() {
          _webImageBytes = base64Decode(savedBase64);
        });
      } catch (_) {}
    }
  }

  void _loadUserProfile() {
    final profile = _storageService.getUserProfile();
    if (profile != null) {
      setState(() {
        userId = profile.id;
        role = profile.role;
      });

      if (profile.role == "user") {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Sorry! You can't generate cards")),
        );
      }
    }
  }

  // ------------------------------------------------------------------
  //  Image picking + persistence
  // ------------------------------------------------------------------
  Future<void> _pickImage() async {
    final ImagePicker picker = ImagePicker();
    try {
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;

      final String fileName = kIsWeb ? image.name : image.path;
      final fileExtension = path.extension(fileName).toLowerCase();
      final mimeType = lookupMimeType(fileName);

      if (mimeType == null || !mimeType.startsWith('image/')) {
        _showSnackBar('Invalid file type. Please select a valid image.');
        return;
      }

      if (fileExtension != '.png' &&
          fileExtension != '.jpg' &&
          fileExtension != '.jpeg') {
        _showSnackBar('Unsupported format. Only PNG and JPEG are allowed.');
        return;
      }

      final bytes = await image.readAsBytes();

      setState(() {
        _eventImage = image;
        _webImageBytes = bytes;
        fileType = fileExtension;
      });

      // Persist so SendEventSaveTheDatePage can use it
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('std_image_${widget.event.id}', base64Encode(bytes));
    } catch (e) {
      if (mounted) _showSnackBar('Failed to pick image: $e');
    }
  }

  // ------------------------------------------------------------------
  //  Send flows
  // ------------------------------------------------------------------
  Future<void> _sendIndividualSaveTheDateRequest() async {
    if (_webImageBytes == null) {
      _showSnackBar('Please pick a Save the Date image first.');
      return;
    }
    if (_fullNameController.text.trim().isEmpty) {
      _showSnackBar("Recipient name can't be empty");
      return;
    }
    if (_phoneNumberController.text.trim().isEmpty) {
      _showSnackBar("Recipient phone number can't be empty");
      return;
    }

    final fullName = _fullNameController.text.trim();
    final phoneNumber = _phoneNumberController.text.trim();

    final requestBody = {
      'user_id': userId,
      'event_id': widget.event.id,
      'full_name': fullName,
      'phone_number': phoneNumber,
      'document_type': fileType ?? 'jpg',
      'document_name': 'save_the_date_${widget.event.id}.jpg',
      'document_file': base64Encode(_webImageBytes!),
    };

    try {
      setState(() => _isLoading = true);
      final uri = Uri.parse('${backend_url}api/send_individual_save_the_date_reguest');
      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        _showSnackBar(response.body);
        if (mounted) Navigator.pop(context);
      } else {
        _showSnackBar('Request failed: ${response.statusCode}');
      }
    } catch (e) {
      _showSnackBar('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
  //  UI helpers
  // ------------------------------------------------------------------
  InputDecoration _buildInputDecoration(String label,
      {String? prefixText, IconData? prefixIcon}) {
    return InputDecoration(
      labelText: label,
      prefixText: prefixText,
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, color: Colors.grey[600])
          : null,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey[400]!),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey[400]!),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.orange[800]!, width: 2),
      ),
      filled: true,
      fillColor: Colors.grey[200],
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
    );
  }

  Widget _buildFeatureChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.blue[100]!, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.blue[700]),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Colors.blue[700],
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImagePicker(bool isLargeScreen) {
    return GestureDetector(
      key: _imagePickerKey,
      onTap: _pickImage,
      child: Container(
        height: isLargeScreen ? 300 : 200,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(12),
        ),
        child: _webImageBytes != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(_webImageBytes!, fit: BoxFit.cover),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate,
                      size: isLargeScreen ? 64 : 48),
                  const SizedBox(height: 8),
                  const Text('Add Save the date photo (700x1080)'),
                ],
              ),
      ),
    );
  }

  // ------------------------------------------------------------------
  //  Tab: Send One (individual)
  // ------------------------------------------------------------------
  Widget _buildAddOneTabContent(bool isLargeScreen) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.notifications_active,
                size: 64, color: Colors.orange[800]),
            const SizedBox(height: 16),
            Text(
              'Send Individual STD Request',
              style: TextStyle(
                fontSize: isLargeScreen ? 24 : 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Send STD to an individual so they remember your event's date.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isLargeScreen ? 16 : 14,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              enabled: false,
              maxLength: 100,
              decoration: _buildInputDecoration('Event Name',
                  prefixIcon: Icons.emoji_events),
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            _buildImagePicker(isLargeScreen),
            const SizedBox(height: 16),
            TextFormField(
              controller: _fullNameController,
              maxLength: 50,
              decoration: _buildInputDecoration('Recipient Name',
                  prefixIcon: Icons.person),
              style: const TextStyle(color: Colors.black87, fontSize: 16),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter recipient name';
                }
                if (value.length > 50) {
                  return 'Recipient name must be 50 characters or less';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phoneNumberController,
              maxLength: 50,
              decoration: _buildInputDecoration('Recipient Phone Number',
                  prefixIcon: Icons.phone),
              style: const TextStyle(color: Colors.black87, fontSize: 16),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter recipient phone number';
                }
                final phone = value.trim();
                if (phone.length > 15) {
                  return "Recipient phone number can't exceed 15 characters";
                }
                final regex = RegExp(r'^(0\d{9}|255\d{9})$');
                if (!regex.hasMatch(phone)) {
                  return 'Invalid number. Use 0XXXXXXXXX or 255XXXXXXXXX';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: isLargeScreen ? 400 : double.infinity,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _sendIndividualSaveTheDateRequest,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.all(12),
                  backgroundColor: Colors.orange[800],
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        'Send STD Request',
                        style: TextStyle(fontSize: 14, color: Colors.white),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  //  Tab: STD (delegates to SendEventSaveTheDatePage)
  // ------------------------------------------------------------------
  Widget _buildSaveTheDatePage(bool isLargeScreen) {
    return SendEventSaveTheDatePage(event: widget.event);
  }

  // ------------------------------------------------------------------
  //  Layouts
  // ------------------------------------------------------------------
  Widget _buildMobileLayout(bool isLargeScreen) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Send STD Requests',
              style: TextStyle(fontSize: 18)),
          centerTitle: false,
          titleSpacing: 0,
          backgroundColor: const Color.fromARGB(255, 240, 244, 247),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Send One'),
              Tab(text: 'STD'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildAddOneTabContent(isLargeScreen),
            _buildSaveTheDatePage(isLargeScreen),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(bool isLargeScreen) {
    return _buildMobileLayout(isLargeScreen); // reuse tabs layout
  }

  @override
  Widget build(BuildContext context) {
    final isLargeScreen = MediaQuery.of(context).size.width > 768;
    return _buildDesktopLayout(isLargeScreen);
  }
}