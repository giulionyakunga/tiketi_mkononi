import 'dart:convert';
import 'dart:io';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:tiketi_mkononi/env.dart';
import 'package:tiketi_mkononi/models/user_profile.dart';
import 'package:tiketi_mkononi/screens/user_information.dart';
import 'package:url_launcher/url_launcher.dart';

class SystemUsersPage extends StatefulWidget {
  final int userId;
  final String token;

  const SystemUsersPage({super.key, required this.userId, required this.token});

  @override 
  State<SystemUsersPage> createState() => _SystemUsersPageState();
}

class _SystemUsersPageState extends State<SystemUsersPage> {
  List<UserProfile> users = [];
  List<UserProfile> users2 = [];
  bool _isSearchBarVisible = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    fetchUsers();
  }

  Future<void> _launchPhoneCall(String phoneNumber) async {
    final Uri launchUri = Uri(
      scheme: 'tel',
      path: phoneNumber,
    );
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not launch phone app')),
      );
    }
  }

  Future<void> _launchEmailApp({ required String recipient, String? subject, String? body}) async {
    final Uri launchUri = Uri(
      scheme: 'mailto',
      path: recipient,
      queryParameters: {
        if (subject != null) 'subject': subject,
        if (body != null) 'body': body,
      },
    );

    try {
      await launchUrl(
        launchUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to launch email: $e')),
      );
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  void _handleSocketException(SocketException e) {
    if (e.osError?.errorCode == 7 || e.osError?.errorCode == 101 || e.osError?.errorCode == 111) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Connection Error'),
          content: const Text('Could not connect to the server. Please check your internet connection.'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    } else {
      _showSnackBar('Connection Error: ${e.message}');
    }
  }

   /// Fetch users from backend
  Future<void> fetchUsers({bool useDNS = true}) async {

    final Uri uri = useDNS ? Uri.parse('${backend_url}api/get_users_only_by_admin/${widget.userId}')
    : Uri.parse('${backend_url_with_fallback_ip}get_users_only_by_admin/${widget.userId}');

    try {

      final response = await http.get(
        uri,
        headers: {
          'Authorization': 'Bearer ${widget.token}',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        List<dynamic> dataList = jsonDecode(response.body);

        if(dataList.length > 0) {
          setState(() {
            users = dataList.map((json) => UserProfile.fromJson2(json)).toList();
            users2 = dataList.map((json) => UserProfile.fromJson2(json)).toList();
          });
        }
      } if (response.statusCode == 401) {
        _showSnackBar('Your session has expired. Please sign in again.');
        _showSessionExpiredDialog(context);
      } else {
        throw Exception('Failed to load users');
      }
    } on SocketException catch (e) {
      debugPrint('Network error occurred:');
      debugPrint('- Exception type: ${e.runtimeType}');
      debugPrint('- Message: ${e.message}');
      
      if (e.osError != null) {
        debugPrint('  - Error number (errno): ${e.osError!.errorCode}');
        debugPrint('  - OS message: ${e.osError!.message}');
        debugPrint('  - errorCode: ${e.osError!.errorCode}');
        debugPrint('  - useDNS: ${useDNS}');

        // Retry with IP if DNS fails (errno = 7) and not already retrying
        if ((e.osError!.errorCode == 11001 || e.osError!.errorCode == 7) && useDNS) {
          debugPrint('DNS failed! Retrying with IP: ${backend_url_with_fallback_ip}...');
          await fetchUsers(useDNS: false); // Recursive retry

          return;
        }
      }

      _handleSocketException(e);
    } catch (e) {
      debugPrint('Error fetching users: $e');
    }
  }

  void _showSessionExpiredDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false, // Prevent dismissing without signing in
      builder: (context) => AlertDialog(
        title: const Text('Session Expired'),
        content: const Text(
          'Your session has expired. Please sign in again to continue using the application.',
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
        ),
        actions: [
          TextButton(
            onPressed: () {
              context.go('/login');
            },
            child: const Text(
              'Sign In',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestCard(UserProfile user) {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${user.firstName} ${user.lastName}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Chip(
                  label: Text(
                    user.role.toUpperCase(),
                    style: const TextStyle(fontSize: 10),
                  ),
                  backgroundColor: user.role.toUpperCase() == 'ADMIN' ? Colors.green[100]
                  : user.role.toUpperCase() == 'ORGANIZER' ? Colors.orange[100]
                  : user.role.toUpperCase().contains('TRANSPORTER') ? Colors.teal[100] 
                  : Colors.blue[100],
                  padding: EdgeInsets.zero,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: BorderSide.none,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'Joined On: ${DateFormat('dd MMM yyyy').format(DateTime.parse(user.createdAt!.toIso8601String()))}',
              overflow: TextOverflow.ellipsis, // Truncates with ellipsis
              style: const TextStyle(
                fontSize: 10,
              ),
            ), 
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.phone, color: Colors.green[800], size: 18),
                  onPressed: () => _launchPhoneCall(user.phoneNumber),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _launchPhoneCall(user.phoneNumber),
                  child: Text(user.phoneNumber),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.email, color: Colors.blue[800], size: 18),
                  onPressed: () => _launchEmailApp(
                    recipient: user.email,
                    subject: 'Tiketi_Mkononi',
                    body: '',
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _launchEmailApp(
                    recipient: user.email,
                    subject: 'Tiketi_Mkononi',
                    body: '',
                  ),
                  child: Text(user.email),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.info, size: 14),
                  label: const Text(
                    'More',
                    style: TextStyle(fontSize: 11),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 12,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => UserInformationPage(user: user),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  
  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text;
    });
    users = _filterUsers(users2);
  }

  List<UserProfile> _filterUsers(List<UserProfile> users) {
    List<UserProfile> filtered = users;
    
    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((user) => 
        user.firstName.toLowerCase().contains(_searchQuery.toLowerCase()) || user.lastName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
        user.email.toLowerCase().contains(_searchQuery.toLowerCase()) || user.phoneNumber.toLowerCase().contains(_searchQuery.toLowerCase())
      ).toList();
    }
    return filtered;
  }

    Widget _buildSearchBar(bool isDarkMode, bool isLargeScreen) {
      final theme = Theme.of(context);
      final colorScheme = theme.colorScheme;

      return Padding(
        padding: EdgeInsets.symmetric(
          vertical: 8,
          horizontal: isLargeScreen ? 200 : 0,
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: isDarkMode
                ? colorScheme.surfaceContainerHighest.withOpacity(0.8)
                : colorScheme.surface.withOpacity(0.9),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDarkMode ? 0.2 : 0.1),
                blurRadius: 12,
                spreadRadius: 1,
                offset: const Offset(0, 3),
              ),
            ],
            border: Border.all(
              color: isDarkMode
                  ? colorScheme.outline.withOpacity(0.3)
                  : colorScheme.outline.withOpacity(0.2),
              width: 1,
            ),
          ),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search user...',
              hintStyle: TextStyle(
                fontSize: isLargeScreen ? 16 : 14,
                color: colorScheme.onSurface.withOpacity(0.6),
              ),
              border: InputBorder.none,
              prefixIcon: Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Icon(
                  Icons.search_rounded,
                  size: isLargeScreen ? 24 : 20,
                  color: isDarkMode ? Colors.white70 : Colors.orange[800]
                ),
              ),
              suffixIcon: _searchQuery.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          size: isLargeScreen ? 24 : 20,
                          color: colorScheme.onSurface.withOpacity(0.6),
                        ),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged();
                          FocusScope.of(context).unfocus();
                        },
                      ),
                    )
                  : null,
              contentPadding: EdgeInsets.symmetric(
                vertical: isLargeScreen ? 18 : 14,
                horizontal: 16,
              ),
              isDense: true,
            ),
            style: TextStyle(
              fontSize: isLargeScreen ? 16 : 14,
              color: colorScheme.onSurface,
            ),
            cursorColor: colorScheme.primary,
            cursorWidth: 1.5,
            cursorHeight: isLargeScreen ? 20 : 18,
            onChanged: (value) => _onSearchChanged(),
          ),
        ),
      );
    }

  PopupMenuItem<String> _buildMenuItem({
    required IconData icon,
    required String text,
    required String value,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 44,
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Colors.grey.shade800,
          ),
          const SizedBox(width: 12),
          Text(
            text,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override 
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    final isLargeScreen = MediaQuery.of(context).size.width > 768;

    return Scaffold(
      appBar: AppBar(
        title: _isSearchBarVisible ? _buildSearchBar(isDarkMode, isLargeScreen) : 
        Text(
          'System Users (${users.length})',
          style: TextStyle(fontSize: 16),
        ),
        
        backgroundColor: const Color.fromARGB(255, 240, 244, 247),
        foregroundColor: Colors.black,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 📅 Date Picker
                if (!_isSearchBarVisible)
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Refreshing users...')),
                    );
                    fetchUsers();
                  },
                ),
                if (!_isSearchBarVisible)
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  tooltip: 'More Options',
                  elevation: 8,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  icon: Icon(
                    Icons.more_vert,
                    color: Colors.orange.shade800,
                    size: 22,
                  ),
                  onSelected: (value) {
                    if (value == 'search') {
                      setState(() {
                        _isSearchBarVisible = !_isSearchBarVisible;
                        _searchController.clear();
                        _onSearchChanged();
                      });
                    }
                  },
                  itemBuilder: (context) => [
                    _buildMenuItem(
                      icon: Icons.search_rounded,
                      text: 'Search User',
                      value: 'search',
                    ),
                    const PopupMenuDivider(),
                  ],
                ),
                if (_isSearchBarVisible)
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(),
                  icon: Icon(
                    Icons.close,
                    color: Colors.orange[800],
                  ),
                  onPressed: () {
                    _searchController.clear();
                    _onSearchChanged();
                    FocusScope.of(context).unfocus();
                    setState(() {
                      _isSearchBarVisible = !_isSearchBarVisible;
                    });
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      body: users.isEmpty
          ? const Center(
              child: Text(
                'No user found',
                style: TextStyle(fontSize: 18),
              ),
            )
          : 
          ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: users.length,
              itemBuilder: (context, index) {
                return  _buildRequestCard(users[index]);
              },
            ),
    );
  }
}