import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_card.dart';
import '../services/auth_service.dart';
import '../services/location_service.dart';
import 'login_screen.dart';
import 'add_stop_screen.dart';
import 'ride_screen.dart';
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  String _currentLocation = 'Loading location...';
  bool _isLocationLoading = true;
  String _selectedCategory = 'All';
  bool _isMapExpanded = false;
  String _mapsPlatform = 'leaflet';
  // ignore: unused_field
  String _googleMapsApiKey = '';
  double _latitude = 19.1672;
  double _longitude = 73.1944;
  final MapController _mapController = MapController();
  List<dynamic> _stops = [];
  List<dynamic> _activeDrivers = [];
  bool _isStopsLoading = false;

  @override
  void initState() {
    super.initState();
    _fetchLocation();
    _loadMapConfig();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkDriverStatus();
    });
  }

  void _loadMapConfig() async {
    final config = await AuthService.fetchConfig();
    if (mounted) {
      setState(() {
        _mapsPlatform = config['maps_platform'] ?? 'leaflet';
        _googleMapsApiKey = config['google_maps_api_key'] ?? '';
      });
    }
  }

  void _checkDriverStatus() async {
    final user = AuthService.currentUser;
    if (user == null) return;

    final List<dynamic> roles = user['roles'] ?? [];
    final bool isDriver = roles.contains('driver');

    if (!isDriver) {
      final prefs = await SharedPreferences.getInstance();
      final bool alreadyAsked = prefs.getBool('driver_prompt_shown') ?? false;

      if (!alreadyAsked) {
        if (mounted) {
          _showDriverPromptDialog(prefs);
        }
      }
    }
  }

  void _showDriverPromptDialog(SharedPreferences prefs) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        final Color dialogBg = isDark ? AppColors.darkCardBg : AppColors.lightCardBg;
        final Color textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
        final Color textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

        return AlertDialog(
          backgroundColor: dialogBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder),
          ),
          title: Text(
            'Are you a driver?',
            style: TextStyle(fontWeight: FontWeight.bold, color: textPrimary),
          ),
          content: Text(
            'Would you like to register as a driver to manage rides and view driver panels?',
            style: TextStyle(color: textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () {
                prefs.setBool('driver_prompt_shown', true);
                Navigator.of(context).pop();
              },
              child: Text(
                'No',
                style: TextStyle(color: textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                prefs.setBool('driver_prompt_shown', true);
                await _updateDriverRole(true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: const Text(
                'Yes',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _updateDriverRole(bool enableDriver) async {
    final user = AuthService.currentUser;
    if (user == null) return;

    final List<dynamic> currentRoles = List<dynamic>.from(user['roles'] ?? []);
    if (enableDriver) {
      if (!currentRoles.contains('driver')) {
        currentRoles.add('driver');
      }
    } else {
      currentRoles.remove('driver');
    }

    final String? error = await AuthService.updateProfile(
      user['name'] ?? '',
      user['email'] ?? '',
      user['mobile_number'] ?? '',
      roles: currentRoles,
    );

    if (error == null) {
      if (mounted) {
        setState(() {
          final bool wasDriver = user['roles']?.contains('driver') ?? false;
          if (wasDriver != enableDriver) {
            if (enableDriver) {
              if (_currentIndex == 1) {
                _currentIndex = 2;
              }
            } else {
              if (_currentIndex == 2) {
                _currentIndex = 1;
              } else if (_currentIndex == 1) {
                _currentIndex = 0;
              }
            }
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(enableDriver ? '🎉 Driver role activated successfully!' : 'Driver role deactivated.'),
            backgroundColor: enableDriver ? AppColors.accentSuccess : AppColors.accentPrimary,
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $error'),
            backgroundColor: AppColors.accentDanger,
          ),
        );
      }
    }
  }

  void _fetchStops() async {
    setState(() {
      _isStopsLoading = true;
    });
    try {
      if (_selectedCategory == 'Ride') {
        final List<dynamic> driversList = await AuthService.fetchActiveDrivers(_latitude, _longitude);
        if (mounted) {
          setState(() {
            _activeDrivers = driversList;
            _stops = [];
            _isStopsLoading = false;
          });
        }
      } else {
        final List<dynamic> stopsList = await AuthService.fetchStops(_latitude, _longitude, _selectedCategory);
        if (mounted) {
          setState(() {
            _stops = stopsList;
            _activeDrivers = [];
            _isStopsLoading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isStopsLoading = false;
        });
      }
    }
  }

  void _launchNavigation(double destLat, double destLng) async {
    final googleMapsUri = Uri.parse('https://www.google.com/maps/dir/?api=1&origin=$_latitude,$_longitude&destination=$destLat,$destLng&travelmode=driving');
    try {
      final success = await launchUrl(googleMapsUri, mode: LaunchMode.externalApplication);
      if (!success) {
        final appleMapsUri = Uri.parse('https://maps.apple.com/?saddr=$_latitude,$_longitude&daddr=$destLat,$destLng');
        await launchUrl(appleMapsUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      try {
        final webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$destLat,$destLng');
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
  }

  void _fetchLocation() async {
    if (!mounted) return;
    setState(() {
      _isLocationLoading = true;
      _currentLocation = 'Fetching location...';
    });

    final locData = await LocationService.getCurrentLocation();
    
    if (locData['status'] == 'success') {
      final double? lat = double.tryParse(locData['latitude'] ?? '');
      final double? lng = double.tryParse(locData['longitude'] ?? '');
      final String addr = locData['address'] ?? 'Unknown Location';
      
      if (mounted) {
        setState(() {
          _currentLocation = addr;
          if (lat != null) _latitude = lat;
          if (lng != null) _longitude = lng;
          _isLocationLoading = false;
        });
        try {
          _mapController.move(LatLng(_latitude, _longitude), 14.0);
        } catch (_) {}
        _fetchStops();
      }

      // Sync to backend database
      await AuthService.updateLocation(lat, lng, addr);
    } else {
      if (mounted) {
        setState(() {
          _currentLocation = locData['address'] ?? 'Location Unavailable';
          _isLocationLoading = false;
        });
      }
    }
  }

  void _showChangeLocationDialog() {
    final controller = TextEditingController(
      text: _currentLocation == 'Loading location...' ||
              _currentLocation == 'Fetching location...' ||
              _currentLocation == 'Location Unavailable'
          ? ''
          : _currentLocation,
    );
    bool isDetecting = false;
    bool isUpdating = false;
    double? detectedLatitude;
    double? detectedLongitude;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: _isDark ? const Color(0xFF1F2A38) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: _cardBorder),
              ),
              title: Text(
                'Change Location',
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Enter a city name or area name (e.g. Dattanagar, Ambernath or Mulund, Mumbai) to search for rides.',
                      style: TextStyle(color: _textSecondary, fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: controller,
                      autofocus: true,
                      style: TextStyle(color: _textPrimary),
                      onChanged: (val) {
                        setDialogState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: 'e.g. Dattanagar, Ambernath',
                        hintStyle: const TextStyle(color: AppColors.textMuted),
                        filled: true,
                        fillColor: _isDark ? AppColors.darkInputBg : AppColors.lightInputBg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        suffixIcon: controller.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, color: AppColors.textMuted, size: 20),
                                onPressed: () {
                                  controller.clear();
                                  setDialogState(() {
                                    detectedLatitude = null;
                                    detectedLongitude = null;
                                  });
                                },
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: _cardBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: _cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.accentPrimary, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      onPressed: isDetecting || isUpdating
                          ? null
                          : () async {
                              setDialogState(() => isDetecting = true);
                              final locData = await LocationService.getCurrentLocation();
                              setDialogState(() {
                                controller.text = locData['address'] ?? '';
                                detectedLatitude = double.tryParse(locData['latitude'] ?? '');
                                detectedLongitude = double.tryParse(locData['longitude'] ?? '');
                                isDetecting = false;
                              });
                            },
                      icon: isDetecting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(AppColors.accentPrimary),
                              ),
                            )
                          : const Icon(Icons.my_location, size: 16, color: AppColors.accentPrimary),
                      label: Text(
                        isDetecting ? 'Detecting Location...' : 'Use Current Location',
                        style: const TextStyle(
                          color: AppColors.accentPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.centerLeft,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
                ),
                ElevatedButton(
                  onPressed: isDetecting || isUpdating
                      ? null
                      : () async {
                          final newLoc = controller.text.trim();
                          if (newLoc.isEmpty) return;

                          setDialogState(() => isUpdating = true);

                          double? lat = detectedLatitude;
                          double? lng = detectedLongitude;
                          String addr = newLoc;

                          if (detectedLatitude == null || detectedLongitude == null) {
                            final locData = await LocationService.getLocationFromCity(newLoc);
                            if (locData['status'] == 'success') {
                              lat = double.tryParse(locData['latitude'] ?? '');
                              lng = double.tryParse(locData['longitude'] ?? '');
                              addr = locData['address'] ?? newLoc;
                            }
                          }

                          setState(() {
                            _currentLocation = addr;
                            if (lat != null) _latitude = lat;
                            if (lng != null) _longitude = lng;
                          });

                          try {
                            _mapController.move(LatLng(_latitude, _longitude), 14.0);
                          } catch (_) {}
                          _fetchStops();

                          // Sync coordinates and address name with API database
                          await AuthService.updateLocation(lat, lng, addr);

                          if (context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: isUpdating
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Dynamic Theme Helpers
  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _cardBg => _isDark ? AppColors.darkCardBg : AppColors.lightCardBg;
  Color get _cardBorder => _isDark ? AppColors.darkCardBorder : AppColors.lightCardBorder;
  Color get _textPrimary => _isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
  Color get _textSecondary => _isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

  // Helper values for logged in user details
  String get _userName => AuthService.currentUser?['name'] ?? 'Guest User';
  String get _userMobile => AuthService.currentUser?['mobile_number'] ?? 'N/A';
  String get _userEmail => AuthService.currentUser?['email'] ?? 'No Email';
  String get _userAvatarLetter => _userName.isNotEmpty ? _userName[0].toUpperCase() : 'U';
  String get _userRoles {
    final roles = AuthService.currentUser?['roles'];
    if (roles is List) {
      return roles.map((e) => e.toString().toUpperCase()).join(' • ');
    }
    return 'USER';
  }

  String get _userInitials {
    final String name = _userName;
    final List<String> parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : 'U';
  }

  @override
  Widget build(BuildContext context) {
    final bool isDriver = AuthService.currentUser?['roles']?.contains('driver') ?? false;

    return Scaffold(
      body: GlassBackground(
        child: IndexedStack(
          index: _currentIndex,
          children: [
            _buildDashboardTab(),
            if (isDriver) const RideScreen(),
            _buildProfileTab(),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: _cardBorder, width: 1)),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
          backgroundColor: _cardBg,
          selectedItemColor: AppColors.accentPrimary,
          unselectedItemColor: AppColors.textMuted,
          showUnselectedLabels: true,
          type: BottomNavigationBarType.fixed,
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'Home',
            ),
            if (isDriver)
              const BottomNavigationBarItem(
                icon: Icon(Icons.directions_car_outlined),
                activeIcon: Icon(Icons.directions_car),
                label: 'Ride',
              ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: DASHBOARD
  // ==========================================
  Widget _buildDashboardTab() {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: _cardBg,
                border: Border.all(color: _cardBorder),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.accentPrimary.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.my_location,
                      color: AppColors.accentPrimary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CURRENT LOCATION',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: _textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _currentLocation,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (_isLocationLoading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(AppColors.accentPrimary),
                      ),
                    )
                  else
                    IconButton(
                      icon: const Icon(Icons.edit_location_alt_outlined, size: 18, color: AppColors.accentPrimary),
                      onPressed: _showChangeLocationDialog,
                      tooltip: 'Set custom location',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildCategoryItem('All', Icons.grid_view, AppColors.accentPrimary),
                        const SizedBox(width: 14),
                        _buildCategoryItem('Ride', Icons.directions_car_rounded, Colors.pinkAccent),
                        const SizedBox(width: 14),
                        _buildCategoryItem('Auto', Icons.electric_rickshaw, Colors.orange),
                        const SizedBox(width: 14),
                        _buildCategoryItem('Taxi', Icons.local_taxi, Colors.teal),
                        const SizedBox(width: 14),
                        _buildCategoryItem('Bus', Icons.directions_bus, Colors.deepPurpleAccent),
                        const SizedBox(width: 14),
                        _buildCategoryItem('Parking', Icons.local_parking, Colors.blue),
                        const SizedBox(width: 14),
                        _buildCategoryItem('Train', Icons.train, Colors.redAccent),
                        const SizedBox(width: 14),
                        _buildCategoryItem('Metro', Icons.subway, Colors.green),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildMapView(),
                  _buildNearestStopsSection(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildNearestStopsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Row(
          children: [
            const Icon(
              Icons.near_me_rounded,
              color: AppColors.accentPrimary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'NEAREST STOPS & TRANSIT',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: _textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            const Spacer(),
            if (!_isStopsLoading && _stops.isNotEmpty)
              Text(
                '${_stops.length} found',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.accentPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isStopsLoading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Column(
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.accentPrimary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Finding nearest locations...',
                    style: TextStyle(
                      fontSize: 12,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (_selectedCategory == 'Ride' && _activeDrivers.isEmpty)
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.directions_car_filled_outlined,
                    size: 32,
                    color: _textSecondary.withOpacity(0.4),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No Active Rides Found',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'There are no drivers online at the moment.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (_selectedCategory != 'Ride' && _stops.isEmpty)
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.location_off_outlined,
                    size: 32,
                    color: _textSecondary.withOpacity(0.4),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No Transit Points Found',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Try changing your location or category selection.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: _textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (_selectedCategory == 'Ride')
          _buildActiveDriversList()
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _stops.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final stop = _stops[index];
              final String name = stop['name'] ?? 'Unnamed Location';
              final String type = stop['type'] ?? 'bus';
              final String city = stop['city'] ?? 'Bengaluru';
              final double? latitude = double.tryParse(stop['latitude']?.toString() ?? '');
              final double? longitude = double.tryParse(stop['longitude']?.toString() ?? '');
              final double? distance = double.tryParse(stop['distance']?.toString() ?? '');

              IconData typeIcon = Icons.directions_bus;
              Color typeColor = Colors.deepPurpleAccent;
              String typeLabel = 'Bus Stop';

              if (type == 'auto') {
                typeIcon = Icons.electric_rickshaw;
                typeColor = Colors.orange;
                typeLabel = 'Auto Stand';
              } else if (type == 'taxi') {
                typeIcon = Icons.local_taxi;
                typeColor = Colors.teal;
                typeLabel = 'Taxi Stand';
              } else if (type == 'parking') {
                typeIcon = Icons.local_parking;
                typeColor = Colors.blue;
                typeLabel = 'Parking Location';
              } else if (type == 'train') {
                typeIcon = Icons.train;
                typeColor = Colors.redAccent;
              } else if (type == 'metro') {
                typeIcon = Icons.subway;
                typeColor = Colors.green;
                typeLabel = 'Metro Station';
              }
              return GlassCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: typeColor.withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            typeIcon,
                            color: typeColor,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: _textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    typeLabel,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: typeColor,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 3,
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: _textSecondary.withOpacity(0.5),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '📍 $city',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: _textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (latitude != null && longitude != null || distance != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (distance != null)
                            Text(
                              '${distance.toStringAsFixed(2)} km away',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accentSuccess,
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          if (latitude != null && longitude != null)
                            ElevatedButton.icon(
                              onPressed: () => _launchNavigation(latitude, longitude),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.accentPrimary.withOpacity(0.12),
                                foregroundColor: AppColors.accentPrimary,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  side: BorderSide(
                                    color: AppColors.accentPrimary.withOpacity(0.2),
                                    width: 1,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.navigation_rounded, size: 10),
                              label: const Text(
                                'Navigate',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildCategoryItem(String label, IconData icon, Color color) {
    final bool isSelected = _selectedCategory == label;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedCategory = label;
        });
        _fetchStops();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: isSelected 
                  ? color.withOpacity(0.15) 
                  : (_isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.03)),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected 
                    ? color.withOpacity(0.7) 
                    : _cardBorder,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Icon(
              icon,
              color: isSelected ? color : _textSecondary,
              size: 24,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              color: isSelected ? _textPrimary : _textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapView() {
    final double screenHeight = MediaQuery.of(context).size.height;
    // Map covers 33% height of the screen (clamped to a minimum of 320px) or 320px height
    final double targetHeight = _isMapExpanded ? (screenHeight * 0.33).clamp(320.0, 450.0) : 64.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      curve: Curves.fastOutSlowIn,
      height: targetHeight,
      decoration: BoxDecoration(
        color: _cardBg,
        border: Border.all(color: _cardBorder),
        borderRadius: BorderRadius.circular(20),
        boxShadow: _isMapExpanded ? [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 12,
            offset: const Offset(0, 6),
          )
        ] : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Header Bar (tap to expand/collapse)
          InkWell(
            onTap: () {
              setState(() {
                _isMapExpanded = !_isMapExpanded;
              });
            },
            child: Container(
              height: 62,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.accentPrimary.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.map_outlined,
                      color: AppColors.accentPrimary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _mapsPlatform == 'google' ? 'MAP VIEW (GOOGLE MAPS)' : 'MAP VIEW (LEAFLET MAPS)',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: _textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isMapExpanded ? 'Tap to collapse map' : 'Tap to expand map view',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: _textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _isMapExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: _textSecondary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          
          // Map Content (Expanded stack)
          if (_isMapExpanded)
            Expanded(
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: LatLng(_latitude, _longitude),
                      initialZoom: 14.0,
                      minZoom: 3.0,
                      maxZoom: 18.0,
                    ),
                    children: [
                      // Real dynamic tile layers
                      TileLayer(
                        urlTemplate: _mapsPlatform == 'google'
                            ? 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}' // Real Google Maps tiles
                            : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', // Real Leaflet OpenStreetMap tiles
                        userAgentPackageName: 'com.example.ridefinder',
                      ),
                      
                      // Marker layers
                      MarkerLayer(
                        markers: [
                          // 1. Center User location marker
                          Marker(
                            point: LatLng(_latitude, _longitude),
                            width: 220,
                            height: 110,
                            alignment: Alignment.center,
                            child: PulsingLocatorDot(
                              initials: _userInitials,
                              location: _currentLocation,
                            ),
                          ),
                          // 2. Dynamic Stops or Ride markers
                          if (_selectedCategory == 'Ride') ...[
                            ..._activeDrivers.map((driver) {
                              final double? driverLat = double.tryParse(driver['latitude']?.toString() ?? '');
                              final double? driverLng = double.tryParse(driver['longitude']?.toString() ?? '');
                              if (driverLat == null || driverLng == null) {
                                return const Marker(
                                  point: LatLng(0, 0),
                                  width: 0,
                                  height: 0,
                                  child: SizedBox.shrink(),
                                );
                              }

                              return Marker(
                                point: LatLng(driverLat, driverLng),
                                width: 36,
                                height: 36,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.pinkAccent,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.pinkAccent.withOpacity(0.4),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      )
                                    ]
                                  ),
                                  child: const Icon(
                                    Icons.directions_car_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              );
                            }),
                          ] else ...[
                            ..._stops.map((stop) {
                              final double? stopLat = double.tryParse(stop['latitude']?.toString() ?? '');
                              final double? stopLng = double.tryParse(stop['longitude']?.toString() ?? '');
                              final String type = stop['type'] ?? 'bus';
                              
                              if (stopLat == null || stopLng == null) {
                                return const Marker(
                                  point: LatLng(0, 0),
                                  width: 0,
                                  height: 0,
                                  child: SizedBox.shrink(),
                                );
                              }
                              
                              IconData typeIcon = Icons.directions_bus;
                              Color typeColor = Colors.deepPurpleAccent;
                              if (type == 'auto') {
                                typeIcon = Icons.electric_rickshaw;
                                typeColor = Colors.orange;
                              } else if (type == 'taxi') {
                                typeIcon = Icons.local_taxi;
                                typeColor = Colors.teal;
                              } else if (type == 'parking') {
                                typeIcon = Icons.local_parking;
                                typeColor = Colors.blue;
                              } else if (type == 'train') {
                                typeIcon = Icons.train;
                                typeColor = Colors.redAccent;
                              } else if (type == 'metro') {
                                typeIcon = Icons.subway;
                                typeColor = Colors.green;
                              }

                              return Marker(
                                point: LatLng(stopLat, stopLng),
                                width: 36,
                                height: 36,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: typeColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
                                    boxShadow: [
                                      BoxShadow(
                                        color: typeColor.withOpacity(0.4),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      )
                                    ]
                                  ),
                                  child: Icon(
                                    typeIcon,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ],
                  ),
                  
                  // 3. Platform specific Watermarks / Attributions
                  if (_mapsPlatform == 'google')
                    Positioned(
                      bottom: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _isDark ? Colors.black.withOpacity(0.5) : Colors.white.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Google',
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            color: _isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        color: _isDark ? Colors.black.withOpacity(0.5) : Colors.white.withOpacity(0.5),
                        child: Text(
                          'Leaflet | © OpenStreetMap',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w500,
                            color: _isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ),
                    ),
                  
                  // 4. Zoom Buttons Overlay
                  Positioned(
                    bottom: 12,
                    right: 12,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildZoomButton(Icons.add, () {
                          try {
                            _mapController.move(
                              _mapController.camera.center,
                              (_mapController.camera.zoom + 0.5).clamp(3.0, 18.0),
                            );
                          } catch (_) {}
                        }),
                        const SizedBox(height: 8),
                        _buildZoomButton(Icons.remove, () {
                          try {
                            _mapController.move(
                              _mapController.camera.center,
                              (_mapController.camera.zoom - 0.5).clamp(3.0, 18.0),
                            );
                          } catch (_) {}
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }


  Widget _buildZoomButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: _isDark ? const Color(0xFF1E293B).withOpacity(0.85) : Colors.white.withOpacity(0.85),
          border: Border.all(color: _cardBorder),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 4,
              offset: const Offset(0, 2),
            )
          ],
        ),
        child: Icon(icon, color: _textPrimary, size: 18),
      ),
    );
  }



  // ==========================================
  // TAB 2: STOPS
  // ==========================================


  // ==========================================
  // TAB 3: PROFILE
  // ==========================================
  Widget _buildProfileTab() {
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Page Title
            Text(
              'My Profile',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: _textPrimary, letterSpacing: -0.5),
            ),
            const SizedBox(height: 24),

            // Profile Card (Glassmorphism card)
            GlassCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.accentPrimary, AppColors.accentSecondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.accentPrimary.withOpacity(0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        )
                      ],
                    ),
                    child: Center(
                      child: Text(
                        _userAvatarLetter,
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _userName,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _userRoles,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accentSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // Details inside card
                  _buildProfileDetailRow('Mobile Number', _userMobile),
                  Divider(color: _cardBorder, height: 24),
                  _buildProfileDetailRow('Email Address', _userEmail),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Driver settings section
            Text(
              'DRIVER PROFILE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.directions_car, color: AppColors.accentPrimary),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Are you driver?',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Toggle role driver',
                            style: TextStyle(fontSize: 11, color: _textSecondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Switch(
                    value: AuthService.currentUser?['roles']?.contains('driver') ?? false,
                    onChanged: (bool value) {
                      _updateDriverRole(value);
                    },
                    activeColor: AppColors.accentPrimary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Actions Section
            Text(
              'ACCOUNT MANAGEMENT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _buildActionRow(
                    icon: Icons.edit_outlined,
                    title: 'Edit Profile Info',
                    subtitle: 'Modify name, email or mobile number',
                    onTap: _showEditProfileDialog,
                  ),
                  Divider(color: _cardBorder, height: 1),
                  _buildActionRow(
                    icon: Icons.lock_outline,
                    title: 'Change Password',
                    subtitle: 'Reset account credential password',
                    onTap: _showChangePasswordDialog,
                  ),
                  Divider(color: _cardBorder, height: 1),
                  _buildActionRow(
                    icon: Icons.delete_forever_outlined,
                    title: 'Delete Account',
                    subtitle: 'Permanently close user profile',
                    color: AppColors.accentDanger,
                    onTap: _showDeleteAccountDialog,
                  ),
                ],
              ),
            ),

            if (AuthService.currentUser?['roles']?.contains('manager') == true) ...[
              const SizedBox(height: 24),
              Text(
                'MANAGER ACTIONS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: _textSecondary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 12),
              GlassCard(
                padding: EdgeInsets.zero,
                child: _buildActionRow(
                  icon: Icons.add_location_alt_outlined,
                  title: 'Add Stop Location',
                  subtitle: 'Register a new transit stop coordinate',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const AddStopScreen(),
                      ),
                    ).then((value) {
                      if (value == true) {
                        _fetchStops();
                      }
                    });
                  },
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Log Out Button
            ElevatedButton(
              onPressed: () async {
                await AuthService.logout();
                if (!mounted) return;
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: AppColors.accentDanger,
                side: const BorderSide(color: AppColors.accentDanger, width: 1.2),
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.logout, size: 18),
                  SizedBox(width: 8),
                  Text('Log Out', style: TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileDetailRow(String label, String value, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
        Text(
          value,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color ?? _textPrimary),
        ),
      ],
    );
  }

  Widget _buildActionRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color? color,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: (color ?? AppColors.accentPrimary).withOpacity(0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color ?? AppColors.accentPrimary, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: color ?? _textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: AppColors.textMuted.withOpacity(0.5),
        size: 20,
      ),
      onTap: onTap,
    );
  }

  void _showEditProfileDialog() {
    final nameController = TextEditingController(text: _userName);
    final emailController = TextEditingController(text: _userEmail);
    final mobileController = TextEditingController(text: _userMobile);
    final formKey = GlobalKey<FormState>();
    bool isUpdating = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: _isDark ? const Color(0xFF1F2A38) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: _cardBorder)),
              title: Text(
                'Edit Profile Info',
                style: TextStyle(color: _textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 360,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Full Name', style: TextStyle(color: _textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: nameController,
                          style: TextStyle(color: _textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Full Name',
                            filled: true,
                            fillColor: _isDark ? AppColors.darkInputBg : AppColors.lightInputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _cardBorder)),
                          ),
                          validator: (value) => value == null || value.trim().isEmpty ? 'Name cannot be empty' : null,
                        ),
                        const SizedBox(height: 16),
                        
                        Text('Email Address', style: TextStyle(color: _textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: emailController,
                          style: TextStyle(color: _textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Email Address',
                            filled: true,
                            fillColor: _isDark ? AppColors.darkInputBg : AppColors.lightInputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _cardBorder)),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) return 'Email cannot be empty';
                            if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value.trim())) return 'Enter a valid email';
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        Text('Mobile Number', style: TextStyle(color: _textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: mobileController,
                          style: TextStyle(color: _textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Mobile Number',
                            filled: true,
                            fillColor: _isDark ? AppColors.darkInputBg : AppColors.lightInputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _cardBorder)),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) return 'Mobile number cannot be empty';
                            if (value.trim().length < 10) return 'Enter a valid mobile number';
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
                ),
                ElevatedButton(
                  onPressed: isUpdating
                      ? null
                      : () async {
                          if (formKey.currentState!.validate()) {
                            setDialogState(() => isUpdating = true);
                            final error = await AuthService.updateProfile(
                              nameController.text.trim(),
                              emailController.text.trim(),
                              mobileController.text.trim(),
                            );
                            if (error == null) {
                              setState(() {}); // Rebuild home screen with new details
                              if (context.mounted) {
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Profile updated successfully!'),
                                    backgroundColor: AppColors.accentSuccess,
                                  ),
                                );
                              }
                            } else {
                              setDialogState(() => isUpdating = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(error),
                                    backgroundColor: AppColors.accentDanger,
                                  ),
                                );
                              }
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: isUpdating
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showChangePasswordDialog() {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isUpdating = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: _isDark ? const Color(0xFF1F2A38) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: _cardBorder)),
              title: Text(
                'Change Password',
                style: TextStyle(color: _textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 360,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Current Password', style: TextStyle(color: _textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: currentPasswordController,
                          obscureText: true,
                          style: TextStyle(color: _textPrimary),
                          decoration: InputDecoration(
                            hintText: '••••••••',
                            filled: true,
                            fillColor: _isDark ? AppColors.darkInputBg : AppColors.lightInputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _cardBorder)),
                          ),
                          validator: (value) => value == null || value.isEmpty ? 'Please enter current password' : null,
                        ),
                        const SizedBox(height: 16),
                        
                        Text('New Password', style: TextStyle(color: _textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: newPasswordController,
                          obscureText: true,
                          style: TextStyle(color: _textPrimary),
                          decoration: InputDecoration(
                            hintText: '••••••••',
                            filled: true,
                            fillColor: _isDark ? AppColors.darkInputBg : AppColors.lightInputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _cardBorder)),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Please enter new password';
                            if (value.length < 6) return 'Password must be at least 6 characters';
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        Text('Confirm New Password', style: TextStyle(color: _textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: confirmPasswordController,
                          obscureText: true,
                          style: TextStyle(color: _textPrimary),
                          decoration: InputDecoration(
                            hintText: '••••••••',
                            filled: true,
                            fillColor: _isDark ? AppColors.darkInputBg : AppColors.lightInputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _cardBorder)),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Please confirm new password';
                            if (value != newPasswordController.text) return 'Passwords do not match';
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
                ),
                ElevatedButton(
                  onPressed: isUpdating
                      ? null
                      : () async {
                          if (formKey.currentState!.validate()) {
                            setDialogState(() => isUpdating = true);
                            final error = await AuthService.updatePassword(
                              currentPasswordController.text,
                              newPasswordController.text,
                            );
                            if (error == null) {
                              if (context.mounted) {
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Password updated successfully!'),
                                    backgroundColor: AppColors.accentSuccess,
                                  ),
                                );
                              }
                            } else {
                              setDialogState(() => isUpdating = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(error),
                                    backgroundColor: AppColors.accentDanger,
                                  ),
                                );
                              }
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: isUpdating
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showDeleteAccountDialog() {
    bool isDeleting = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: _isDark ? const Color(0xFF1F2A38) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: _cardBorder)),
              title: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: AppColors.accentDanger),
                  SizedBox(width: 8),
                  Text('Delete Account', style: TextStyle(color: AppColors.accentDanger, fontWeight: FontWeight.bold)),
                ],
              ),
              content: const Text(
                'Are you absolutely sure you want to delete your account? This action is permanent, and you will lose access to all your ride logs, bookings, and profile settings immediately.',
                style: TextStyle(fontSize: 14),
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
                ),
                ElevatedButton(
                  onPressed: isDeleting
                      ? null
                      : () async {
                          setDialogState(() => isDeleting = true);
                          final error = await AuthService.deleteAccount();
                          if (error == null) {
                            if (context.mounted) {
                              Navigator.of(context).pop();
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(builder: (context) => const LoginScreen()),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Your account has been deleted.'),
                                  backgroundColor: AppColors.accentSuccess,
                                ),
                              );
                            }
                          } else {
                            setDialogState(() => isDeleting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(error),
                                  backgroundColor: AppColors.accentDanger,
                                ),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentDanger,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: isDeleting
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text('Delete permanently'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _callDriver(String mobileNumber, int driverId) async {
    // Log the enquiry in the background
    AuthService.logEnquiry(
      driverId: driverId,
      latitude: _latitude,
      longitude: _longitude,
      location: _currentLocation,
    );

    final phoneUri = Uri.parse('tel:$mobileNumber');
    try {
      final canCall = await canLaunchUrl(phoneUri);
      if (!mounted) return;
      if (canCall) {
        await launchUrl(phoneUri);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not initiate call to $mobileNumber'),
            backgroundColor: AppColors.accentDanger,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error calling $mobileNumber'),
          backgroundColor: AppColors.accentDanger,
        ),
      );
    }
  }

  Widget _buildActiveDriversList() {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _activeDrivers.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final driver = _activeDrivers[index];
        final String name = driver['name'] ?? 'Driver';
        final String mobileNumber = driver['mobile_number'] ?? '';
        final double? latitude = double.tryParse(driver['latitude']?.toString() ?? '');
        final double? longitude = double.tryParse(driver['longitude']?.toString() ?? '');
        
        final vehicle = driver['selected_vehicle'];
        final String vehicleDesc = vehicle != null
            ? '${vehicle['make'] ?? ''} ${vehicle['model'] ?? ''} (${vehicle['number_plate'] ?? ''})'
            : 'No vehicle selected';
        final String seatingDesc = vehicle != null
            ? '${vehicle['capacity'] ?? '4'} seats'
            : '';

        final String? profilePhoto = driver['profile_photo'];

        final String updatedAt = driver['updated_at'] ?? '';
        String formattedTime = '';
        if (updatedAt.isNotEmpty) {
          try {
            final dateTime = DateTime.parse(updatedAt).toLocal();
            final hour = dateTime.hour;
            final minute = dateTime.minute.toString().padLeft(2, '0');
            final period = hour >= 12 ? 'PM' : 'AM';
            final formattedHour = hour % 12 == 0 ? 12 : hour % 12;
            formattedTime = '$formattedHour:$minute $period';
          } catch (_) {}
        }
        final String latStr = latitude != null ? latitude.toStringAsFixed(4) : '';
        final String lngStr = longitude != null ? longitude.toStringAsFixed(4) : '';

        return GlassCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundImage: (profilePhoto != null && profilePhoto.startsWith('http'))
                        ? NetworkImage(profilePhoto)
                        : null,
                    backgroundColor: AppColors.accentPrimary.withOpacity(0.12),
                    child: (profilePhoto == null || !profilePhoto.startsWith('http'))
                        ? const Icon(Icons.person, color: AppColors.accentPrimary, size: 20)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: _textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          vehicleDesc,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: _textSecondary,
                          ),
                        ),
                        if (seatingDesc.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            seatingDesc,
                            style: TextStyle(
                              fontSize: 10,
                              color: _textSecondary.withOpacity(0.8),
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: AppColors.accentSuccess,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Live${formattedTime.isNotEmpty ? ' • $formattedTime' : ''}${latStr.isNotEmpty && lngStr.isNotEmpty ? ' • Lat: $latStr, Lng: $lngStr' : ''}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.accentSuccess,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Distance on the left
                  if (driver['distance'] != null)
                    Text(
                      '${double.parse(driver['distance'].toString()).toStringAsFixed(2)} km away',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accentSuccess,
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  
                  // Action buttons on the right
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (mobileNumber.isNotEmpty) ...[
                        OutlinedButton.icon(
                          onPressed: () => _callDriver(mobileNumber, driver['id']),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: BorderSide(
                              color: AppColors.accentPrimary.withOpacity(0.2),
                              width: 1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.phone_rounded, size: 10, color: AppColors.accentPrimary),
                          label: const Text(
                            'Call Driver',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.accentPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (latitude != null && longitude != null)
                        ElevatedButton.icon(
                          onPressed: () => _launchNavigation(latitude, longitude),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accentPrimary.withOpacity(0.12),
                            foregroundColor: AppColors.accentPrimary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(
                                color: AppColors.accentPrimary.withOpacity(0.2),
                                width: 1,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.navigation_rounded, size: 10),
                          label: const Text(
                            'Navigate',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class PulsingLocatorDot extends StatefulWidget {
  final String initials;
  final String location;
  const PulsingLocatorDot({
    super.key,
    required this.initials,
    required this.location,
  });

  @override
  State<PulsingLocatorDot> createState() => _PulsingLocatorDotState();
}

class _PulsingLocatorDotState extends State<PulsingLocatorDot> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Outer Pulsing Ring
            Container(
              width: 44 * _controller.value,
              height: 44 * _controller.value,
              decoration: BoxDecoration(
                color: AppColors.accentPrimary.withOpacity(1.0 - _controller.value),
                shape: BoxShape.circle,
              ),
            ),
            
            // Initials Avatar in the center
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.accentPrimary, AppColors.accentSecondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accentPrimary.withOpacity(0.3),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  )
                ],
              ),
              child: Center(
                child: Text(
                  widget.initials,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class MapBackgroundPainter extends CustomPainter {
  final bool isDark;
  final Color roadColor;
  final String platform;

  MapBackgroundPainter({
    required this.isDark,
    required this.roadColor,
    required this.platform,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (platform == 'google') {
      // Sleek Google Maps styling: clean continuous lines
      final paint = Paint()
        ..color = roadColor
        ..strokeWidth = 20.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final thinPaint = Paint()
        ..color = roadColor.withOpacity(roadColor.opacity * 0.4)
        ..strokeWidth = 10.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      canvas.drawLine(Offset(0, size.height * 0.45), Offset(size.width, size.height * 0.48), paint);
      canvas.drawLine(Offset(size.width * 0.35, 0), Offset(size.width * 0.4, size.height), paint);
      canvas.drawLine(Offset(0, 0), Offset(size.width, size.height), thinPaint);
      canvas.drawLine(Offset(size.width, 0), Offset(0, size.height * 0.8), thinPaint);
      canvas.drawLine(Offset(0, size.height * 0.75), Offset(size.width, size.height * 0.72), paint);
    } else {
      // Leaflet / OpenStreetMap styling: classic orange/grey colored roads
      final Color mainRoadColor = isDark ? const Color(0xFFD97706).withOpacity(0.15) : const Color(0xFFFCD34D);
      final Color sideRoadColor = isDark ? Colors.white.withOpacity(0.05) : Colors.white;

      final paintOutline = Paint()
        ..color = isDark ? Colors.black.withOpacity(0.3) : Colors.grey.withOpacity(0.4)
        ..strokeWidth = 26.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final paintCore = Paint()
        ..color = mainRoadColor
        ..strokeWidth = 20.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final sidePaintOutline = Paint()
        ..color = isDark ? Colors.black.withOpacity(0.2) : Colors.grey.withOpacity(0.3)
        ..strokeWidth = 16.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final sidePaintCore = Paint()
        ..color = sideRoadColor
        ..strokeWidth = 12.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      // Draw primary highways with outlines
      canvas.drawLine(Offset(0, size.height * 0.45), Offset(size.width, size.height * 0.48), paintOutline);
      canvas.drawLine(Offset(0, size.height * 0.45), Offset(size.width, size.height * 0.48), paintCore);

      canvas.drawLine(Offset(size.width * 0.35, 0), Offset(size.width * 0.4, size.height), paintOutline);
      canvas.drawLine(Offset(size.width * 0.35, 0), Offset(size.width * 0.4, size.height), paintCore);

      // Draw side roads
      canvas.drawLine(Offset(0, 0), Offset(size.width, size.height), sidePaintOutline);
      canvas.drawLine(Offset(0, 0), Offset(size.width, size.height), sidePaintCore);

      canvas.drawLine(Offset(size.width, 0), Offset(0, size.height * 0.8), sidePaintOutline);
      canvas.drawLine(Offset(size.width, 0), Offset(0, size.height * 0.8), sidePaintCore);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

