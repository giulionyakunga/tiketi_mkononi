import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiketi_mkononi/env.dart';
import 'package:tiketi_mkononi/l10n/app_localizations.dart';
import 'package:tiketi_mkononi/models/ad.dart';
import 'package:tiketi_mkononi/screens/ad/ad_service.dart';
import 'package:tiketi_mkononi/screens/events_page.dart';
import 'package:tiketi_mkononi/services/storage_service.dart';
import 'package:tiketi_mkononi/widgets/category_grid.dart';
import 'package:tiketi_mkononi/widgets/category_grid2.dart';
import 'package:tiketi_mkononi/widgets/featured_events.dart';
import 'package:tiketi_mkononi/models/event.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'platform_detector.dart';
import 'package:tiketi_mkononi/widgets/home_ads.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  String _searchQuery = '';
  List<Event> eventsList = [];
  late final StorageService _storageService;
  bool _isAppActive = true;
  bool _isNewVerionAvailable = false;
  int userId = 0;
  String role = '';
  String token = '';
  int companyId = 0;
  int officeId = 0;
  int shopId = 0;
  int paidSms = 0;
  String companyName = "";
  String shopName = "";
  String userName = "";
  String userPhoneNumber = "";
  String tin = "";

  List<Ad> ads = [];
  AdService adService = AdService();

  final TextEditingController _searchController = TextEditingController();
  bool useDNS_2 = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeServices();
    
    if (!kIsWeb) checkForUpdates(context);
  }

  Future<void> _initializeServices() async {
    final prefs = await SharedPreferences.getInstance();
    useDNS_2 = await prefs.getBool('use_dns') ?? true;

    _storageService = StorageService(prefs);
    _loadUserProfile();

    await _loadCachedAds();
    await _loadCachedEvents();

    await _fetchAds(); // Add this line

  }

  Future<void> _fetchAds() async {
    final fetchedAds = await adService.getAds(userId);

    debugPrint('Fetched Ads: ${fetchedAds}');
    debugPrint('Number of fetchedAds: ${fetchedAds.length}');

    debugPrint('Number of ads: ${ads.length}');
    
    setState(() {
      ads = fetchedAds;
    });

    debugPrint('Number of ads: ${ads.length}');
  }

  void _loadUserProfile() {
    final profile = _storageService.getUserProfile();
    if (profile != null) {

      setState(() {
        userId = profile.id;
        role = profile.role;
        token = profile.token;
        companyId = profile.companyId;
        officeId = profile.officeId;
        shopId = profile.shopId;
        paidSms = profile.paidSms;
        companyName = profile.companyName;
        shopName = profile.shopName;
        userName = profile.firstName;
        userPhoneNumber = profile.phoneNumber;
        tin = profile.tin;
      });
      getUserRole();
      fetchEvents();
    }else {
      fetchEvents();
    }
  }

  void _reloadUserProfile() {
    final profile = _storageService.getUserProfile();
    if (profile != null) {
      setState(() {
        userId = profile.id;
        role = profile.role;
        token = profile.token;
        companyId = profile.companyId;
        officeId = profile.officeId;
        shopId = profile.shopId;
        paidSms = profile.paidSms;
        companyName = profile.companyName;
        shopName = profile.shopName;
        userName = profile.firstName;
        userPhoneNumber = profile.phoneNumber;
        tin = profile.tin;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() {
      _isAppActive = state == AppLifecycleState.resumed;
    });
  }

  Future<void> _loadCachedEvents() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? cachedData = prefs.getString('cached_events');

    if (cachedData != null) {
      List<dynamic> dataList = jsonDecode(cachedData);
      setState(() {
        eventsList = dataList.map((json) => Event.fromJson(json)).toList();
      });
    }
  }

  Future<void> _loadCachedAds() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? cachedData = prefs.getString('cached_ads');

    if (cachedData != null) {
      List<dynamic> dataList = jsonDecode(cachedData);
      setState(() { 
        ads = dataList.map((json) => Ad.fromJson(json)).toList();
      });
    }
  }

  Future<void> getUserRole({bool useDNS = true}) async {
    final Uri uri = useDNS ? Uri.parse('${backend_url}api/get_user_role/$userId') // Original URL 
    : Uri.parse('${backend_url_with_fallback_ip}get_user_role/$useDNS'); // Use IP
        
    try {
      final response = await http.get(uri);
      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        debugPrint('response.body : ${response.body}');
        
        setState(() {
          companyId = responseData['company_id'] ?? 0;
          officeId = responseData['office_id'] ?? 0;
          shopId = responseData['shop_id'] ?? 0;
          paidSms = responseData['paid_sms'] ?? 0;
          role = responseData['role'];
          companyName = responseData['company_name']  ?? '';
          shopName = responseData['shop_name']  ?? '';
          userName = responseData['first_name'];
          userPhoneNumber = '${responseData['phone_number']}';
          tin = '${responseData['tin']}';
        });
        var profile = _storageService.getUserProfile();
        profile!.role =  responseData['role'];
        profile.companyId =  responseData['company_id']  ?? 0;
        profile.companyName =  responseData['company_name']  ?? '';
        profile.paidSms =  responseData['paid_sms']  ?? 0;
        profile.shopName = responseData['shop_name']  ?? '';
        await _storageService.saveUserProfile(profile);

        await _savePaidSmsBalance(profile.paidSms);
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
          await getUserRole(useDNS: false); // Recursive retry

          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('use_dns', false);
          return;
        }
      }

      _handleSocketException(e);
    } catch (e) {
      debugPrint('Error getting user role: $e');
    } finally {
      debugPrint('Process finished');
    }
  }

  Future<void> _savePaidSmsBalance(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('paid_sms_balance', value);
  }

  Future<void> fetchEvents({bool useDNS = true}) async {
    if (!_isAppActive) return;

    try {
      final Uri uri = useDNS ? Uri.parse('${backend_url}api/events/$userId') // Original URL
      : Uri.parse('${backend_url_with_fallback_ip}events/$userId'); // Use IP
            
      final response = await http.get(uri);

      if (response.statusCode == 200) {
        List<dynamic> dataList = jsonDecode(response.body);
        List<Event> events = dataList.map((json) => Event.fromJson(json)).toList();

        setState(() => eventsList = events);

        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('cached_events', jsonEncode(dataList));

        if(useDNS){
          if(!useDNS_2) {
            await prefs.setBool('use_dns', true);

            setState(() {
              useDNS_2 = true;
            });
          }
        }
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
            await fetchEvents(useDNS: false); // Recursive retry

            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('use_dns', false);
            return;
          }
        }
      } catch (e) {
      debugPrint('Error fetching events here: $e');
    }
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

  Future<void> refreshMethod() async {
    await fetchEvents();
    await getUserRole();
    await _fetchAds();
  }

  List<Event> _getFilteredEvents() {
    return _searchQuery.isEmpty
    ? eventsList.where((event) => event.visibility == 'public').toList() // Apply visibility filter
    : eventsList.where((event) => (event.name.toLowerCase().contains(_searchQuery.toLowerCase()) && event.visibility == 'public')).toList();
  }


  Future<void> checkForUpdates(BuildContext context, {bool useDNS = true}) async {
    // Get current app version
    final packageInfo = await PackageInfo.fromPlatform();
    String installedVersion = packageInfo.version;

    String latestVersion = "";
    String operatingSystem = "";
    if(kIsWeb) {
      operatingSystem = 'web';
    } else {
      operatingSystem = Platform.operatingSystem; // Hardcoded for example
    }

    try {
      final Uri uri = useDNS ? Uri.parse('${backend_url}api/application_information/$userId/$installedVersion/$operatingSystem') // Original URL 
      : Uri.parse('${backend_url_with_fallback_ip}application_information/$userId/$installedVersion/$operatingSystem'); // Use IP

      final response = await http.get(uri);
      if (response.statusCode == 200) {
        final applicationInformation = jsonDecode(response.body);
        if (applicationInformation['app_version'] != "") {
          latestVersion = applicationInformation['app_version'];
          SharedPreferences prefs = await SharedPreferences.getInstance();
          await prefs.setString('application_information', response.body);
        }

        if(useDNS){
          if(!useDNS_2) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('use_dns', true);

            setState(() {
              useDNS_2 = true;
            });
          }
        }
      }
    } on SocketException catch (e) {
      debugPrint('Network error occurred:');
      debugPrint('- Exception type: ${e.runtimeType}');
      debugPrint('- Message: ${e.message}');
      
      if (e.osError != null) {
        debugPrint('  - Error number (errno): ${e.osError!.errorCode}');
        debugPrint('  - OS message: ${e.osError!.message}');

        // Retry with IP if DNS fails (errno = 7) and not already retrying
        if ((e.osError!.errorCode == 11001 || e.osError!.errorCode == 7) && useDNS) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('use_dns', false);
            
          debugPrint('DNS failed! Retrying with IP: ${backend_url_with_fallback_ip}...');
          await checkForUpdates(context, useDNS: false); // Recursive retry
          return;
        }
      }
    } catch (e) {}

    if (installedVersion.compareTo(latestVersion) < 0) {
      setState(() {
        _isNewVerionAvailable = true;
      });
      showNewUpdateAvailableDialog();
    }
  }

  Future<void> _launchStore() async {  
    const appStoreUrl = "https://apps.apple.com/app/id6746575990"; // iOS
    const playStoreUrl = "https://play.google.com/store/apps/details?id=com.telabs.tiketi_mkononi"; // Android

    Uri storeUrl;
    if(kIsWeb) {
      storeUrl = Uri.parse(
        isAndroidWeb() ? playStoreUrl : appStoreUrl,
      );
    }else {
      storeUrl = Uri.parse(
        Platform.isAndroid ? playStoreUrl : appStoreUrl,
      );
    }

    if (!await launchUrl(storeUrl, mode: LaunchMode.externalApplication)) {
      throw Exception("Could not launch $storeUrl");
    }
  }

  void showNewUpdateAvailableDialog() {
     showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text("Update Available"),
          content: const Text("A new version of the app is available. Please update to enjoy the latest features."),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Later"),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _launchStore();
              },
              child: const Text("Update Now"),
            ),
          ],
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;
    final filteredEvents = _getFilteredEvents();
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 600;

    return Scaffold(
      appBar: isWideScreen
      ? null // No app bar for wide screens (we'll use our own)
      : AppBar(
        title: Text(
          'Tiketi Mkononi',
          style: TextStyle(
            fontWeight: FontWeight.normal,
            fontSize: 24,
            color: Colors.orange[800],
          ),
        ),
        centerTitle: false,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color.fromARGB(255, 240, 244, 247),
                Color.fromARGB(255, 240, 244, 247)
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        actions: [
          if(!kIsWeb && _isNewVerionAvailable)
          IconButton(
            icon: const Icon(Icons.system_update_rounded),
            color: Colors.blue,
            onPressed: () => showNewUpdateAvailableDialog(),
          ),
          if(kIsWeb && isAndroidWeb())
          IconButton(
            icon: const Icon(Icons.system_update_rounded),
            color: Colors.blue,
            onPressed: () => 
            // New update available
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text("Get App on Google Play"),
                content: const Text("Get the mobile app for a better experience and more features 🚀"),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Later"),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _launchStore();
                    },
                    child: const Text("Get app"),
                  ),
                ],
              ),
            ),
          ),
          if(kIsWeb && isIOSWeb())
          IconButton(
            icon: const Icon(Icons.system_update_rounded),
            color: Colors.green,
            onPressed: () => 
            // New update available
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text("Get App on the App Store"),
                content: const Text("Get the mobile app for a better experience and more features 🚀"),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Later"),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _launchStore();
                    },
                    child: const Text("Get app"),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refreshMethod,
        color: Colors.orange[800],
        backgroundColor: isDarkMode ? Colors.grey[900] : Colors.white,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (isWideScreen)
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color.fromARGB(255, 240, 244, 247),
                      Color.fromARGB(255, 240, 244, 247)
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      'Tiketi Mkononi',
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 28,
                        color: Colors.orange[800],
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 400,
                      child: _buildSearchBar(isDarkMode),
                    ),
                  ],
                ),
              ),
            ),
            
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: isWideScreen ? 40 : 16,
                vertical: isWideScreen ? 0 : 16,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (!isWideScreen) _buildSearchBar(isDarkMode),

                  const SizedBox(height: 5),

                  // ==============================
                  // HOME PAGE ADS
                  // ==============================
                  if (ads.isNotEmpty && _searchQuery.isEmpty) ...[
                    HomeAds(
                      userId: userId,
                      role: role,
                      useDNS: useDNS_2,
                      ads: ads
                    ),

                    const SizedBox(height: 10),
                  ],

                  if (ads.isEmpty || _searchQuery.isNotEmpty)
                  // ==============================
                  // FEATURED EVENTS
                  // ==============================
                  _buildFeaturedEventsSection(
                    isDarkMode,
                    filteredEvents,
                    isWideScreen,
                  ),

                  if (ads.isEmpty)
                  const SizedBox(height: 10),

                  // ==============================
                  // CATEGORIES
                  // ==============================
                  _buildCategoriesSection(
                    isDarkMode,
                    filteredEvents,
                    isWideScreen,
                  ),

                  const SizedBox(height: 10),
                ]),
              ),
            ),

          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar(bool isDarkMode) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        color: isDarkMode
            ? Colors.black.withOpacity(0.3)
            : Colors.white.withOpacity(0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
        border: Border.all(
          color: isDarkMode
              ? Colors.white.withOpacity(0.2)
              : Colors.grey.withOpacity(0.3),
        ),
      ),
      child: SearchBar(
        controller: _searchController,
        hintText: '${AppLocalizations.of(context)!.searchEvent}...',
        hintStyle: WidgetStateTextStyle.resolveWith(
          (states) => TextStyle(
            color: isDarkMode ? Colors.white70 : Colors.grey[600],
          ),
        ),
        backgroundColor: WidgetStateProperty.all(
          isDarkMode ? Colors.transparent : Colors.white.withOpacity(0.7),
        ),
        elevation: WidgetStateProperty.all(0),
        side: WidgetStateProperty.all(BorderSide.none),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 16),
        ),
        leading: Icon(
          Icons.search,
          color: isDarkMode ? Colors.white70 : Colors.orange[800],
        ),
        trailing: [
          if (_searchQuery.isNotEmpty)
            IconButton(
              icon: Icon(
                Icons.close,
                color: isDarkMode ? Colors.white70 : Colors.orange[800],
              ),
              onPressed: () {
                setState(() {
                  _searchQuery = '';
                  _searchController.clear();
                });
              },
            ),
        ],
        onChanged: (value) => setState(() => _searchQuery = value),
      ),
    );
  }

  Widget _buildFeaturedEventsSection(bool isDarkMode, List<Event> filteredEvents, bool isWideScreen) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppLocalizations.of(context)!.featuredEvents,
                style: TextStyle(
                  fontSize: isWideScreen ? 24 : 20,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black87,
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const EventsPage(),
                    ),
                  );
                },
                child: Text(
                  AppLocalizations.of(context)!.seeAll,
                  style: TextStyle(
                    fontSize: isWideScreen ? 18 : null,
                    color: isDarkMode ? Colors.purpleAccent : Colors.orange[800],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        FeaturedEvents(
          events: filteredEvents,
          userId: userId,
          role: role,
          refreshMethod: refreshMethod,
          useDNS: useDNS_2,
        ),
      ],
    ); 
  }

  Widget _buildCategoriesSection(bool isDarkMode, List<Event> filteredEvents, bool isWideScreen) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            AppLocalizations.of(context)!.categories,
            style: TextStyle(
              fontSize: isWideScreen ? 24 : 20,
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white : Colors.black87,
            ),
          ),
        ),
        const SizedBox(height: 10),
        (!isWideScreen) ? CategoryGrid(
          userId: userId, role: role, token: token, companyId: companyId, officeId: officeId, shopId: shopId, companyName: companyName, shopName: shopName, userName: userName, userPhoneNumber: userPhoneNumber, tin: tin, refreshMethod: _reloadUserProfile,
        ) :
        CategoryGrid2(
          events: filteredEvents,
          userId: userId, role: role, token: token, companyId: companyId, officeId: officeId, shopId: shopId, companyName: companyName, shopName: shopName, userName: userName, userPhoneNumber: userPhoneNumber, tin: tin, refreshMethod: _reloadUserProfile,
          // isWideScreen: isWideScreen,
        ),
      ],
    );
  }
}