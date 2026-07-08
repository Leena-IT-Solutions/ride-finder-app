import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../services/auth_service.dart';
import '../services/location_service.dart';
import 'login_screen.dart';

class RideScreen extends StatefulWidget {
  const RideScreen({super.key});

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen>
    with SingleTickerProviderStateMixin {
  bool _isOnline = false;
  double _todayEarnings = 450.00;
  int _completedRides = 3;
  double _hoursOnline = 2.5;

  List<dynamic> _recentEnquiries = [];
  bool _isLoadingEnquiries = false;

  Timer? _locationTimer;
  int _locationUpdateInterval = 20;
  String? _lastLocationTime;
  String? _lastLocationCoords;
  double? _driverLat;
  double? _driverLng;

  String? _selectedProfilePhoto;
  String? _selectedLicensePhoto;
  bool _isSubmittingProfile = false;
  bool _isEditingProfile = false;

  bool _hasCompleteProfile() {
    final user = AuthService.currentUser;
    final String? profilePhoto = user?['profile_photo'];
    final String? licensePhoto = user?['drivers_license_photo'];
    return profilePhoto != null &&
        profilePhoto.isNotEmpty &&
        licensePhoto != null &&
        licensePhoto.isNotEmpty;
  }

  late AnimationController _pulseController;

  // Mock list of upcoming requests
  final List<Map<String, dynamic>> _mockRequests = [
    {
      'id': 'REQ-879',
      'passenger': 'Amit Kumar',
      'pickup': 'Majestic Bus Stand',
      'dropoff': 'Indiranagar Metro Station',
      'distance': '7.4 km',
      'fare': 180.00,
    },
    {
      'id': 'REQ-234',
      'passenger': 'Priya Sharma',
      'pickup': 'Koramangala 5th Block',
      'dropoff': 'HSR Layout Sector 3',
      'distance': '4.2 km',
      'fare': 110.00,
    },
  ];

  Map<String, dynamic>? _activeRide;
  bool _isSimulatingRide = false;
  double _rideProgress = 0.0;
  Timer? _rideTimer;

  // List of completed rides
  final List<Map<String, dynamic>> _recentRides = [
    {
      'time': '10:45 AM',
      'pickup': 'Indiranagar',
      'dropoff': 'MG Road',
      'fare': 120.00,
    },
    {
      'time': '09:15 AM',
      'pickup': 'Yeshwanthpur',
      'dropoff': 'Malleshwaram',
      'fare': 150.00,
    },
    {
      'time': '08:30 AM',
      'pickup': 'Hebbal',
      'dropoff': 'Manyata Tech Park',
      'fare': 180.00,
    },
  ];

  @override
  void initState() {
    super.initState();
    final user = AuthService.currentUser;
    _isOnline = user?['is_online'] == true;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    if (_isOnline) {
      _pulseController.repeat();
      _startLocationUpdates();
    }
    // Reference to avoid unused warning while incoming requests are disabled
    if (DateTime.now().year < 2020) {
      _acceptRide({});
    }
    _refreshProfileData();
    _fetchEnquiries();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final config = await AuthService.fetchConfig();
      if (mounted) {
        setState(() {
          _locationUpdateInterval = config['driver_location_update_interval'] ?? 20;
        });
        if (_isOnline) {
          _startLocationUpdates();
        }
      }
    } catch (_) {}
  }

  void _startLocationUpdates() {
    _locationTimer?.cancel();
    _updateDriverLocation();
    _locationTimer = Timer.periodic(Duration(seconds: _locationUpdateInterval), (timer) {
      if (_isOnline) {
        _updateDriverLocation();
      } else {
        timer.cancel();
      }
    });
  }

  void _stopLocationUpdates() {
    _locationTimer?.cancel();
    _locationTimer = null;
  }

  Future<void> _updateDriverLocation() async {
    final locationData = await LocationService.getCurrentLocation();
    if (locationData['status'] == 'success') {
      final double? lat = double.tryParse(locationData['latitude'] ?? '');
      final double? lng = double.tryParse(locationData['longitude'] ?? '');
      final String address = locationData['address'] ?? '';

      if (lat != null && lng != null) {
        final error = await AuthService.updateLocation(lat, lng, address);
        if (error == null && mounted) {
          final now = DateTime.now();
          final hour = now.hour > 12 ? now.hour - 12 : (now.hour == 0 ? 12 : now.hour);
          final ampm = now.hour >= 12 ? 'PM' : 'AM';
          final minute = now.minute.toString().padLeft(2, '0');
          final second = now.second.toString().padLeft(2, '0');
          setState(() {
            _lastLocationTime = '$hour:$minute:$second $ampm';
            _lastLocationCoords = 'Lat: ${lat.toStringAsFixed(4)}, Lng: ${lng.toStringAsFixed(4)}';
            _driverLat = lat;
            _driverLng = lng;
          });
        }
      }
    }
  }

  Future<void> _fetchEnquiries() async {
    if (!mounted) return;
    setState(() {
      _isLoadingEnquiries = true;
    });
    final enquiries = await AuthService.fetchRecentEnquiries();
    if (!mounted) return;
    setState(() {
      _recentEnquiries = enquiries;
      _isLoadingEnquiries = false;
    });
  }

  void _callPassenger(String mobileNumber) async {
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

  void _launchNavigation(double destLat, double destLng) async {
    final googleMapsUri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$destLat,$destLng&travelmode=driving');
    try {
      final success = await launchUrl(googleMapsUri, mode: LaunchMode.externalApplication);
      if (!success) {
        final appleMapsUri = Uri.parse('https://maps.apple.com/?daddr=$destLat,$destLng');
        await launchUrl(appleMapsUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      try {
        final webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$destLat,$destLng');
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
  }

  Future<void> _refreshProfileData() async {
    final String? error = await AuthService.refreshProfile();
    if (error == null && mounted) {
      setState(() {
        final user = AuthService.currentUser;
        _isOnline = user?['is_online'] == true;
        if (_isOnline) {
          _pulseController.repeat();
        } else {
          _pulseController.stop();
        }
      });
    }
    _fetchEnquiries();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _rideTimer?.cancel();
    _locationTimer?.cancel();
    super.dispose();
  }

  Future<void> _toggleOnline(bool value) async {
    if (value) {
      if (!_hasCompleteProfile()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '⚠️ Please complete your driver profile to go online.',
            ),
            backgroundColor: AppColors.accentDanger,
          ),
        );
        return;
      }
      final user = AuthService.currentUser;
      final String? selectedVehicleId = user?['selected_vehicle_id']
          ?.toString();
      if (selectedVehicleId == null || selectedVehicleId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ Please add and select a vehicle to go online.'),
            backgroundColor: AppColors.accentDanger,
          ),
        );
        return;
      }
      final String verificationStatus = user?['driver_verification_status'] ?? 'unsubmitted';
      if (verificationStatus != 'verified') {
        String msg = '⚠️ Your driver account is not verified yet.';
        if (verificationStatus == 'pending') {
          msg = '⏳ Your driver documents are currently pending verification.';
        } else if (verificationStatus == 'rejected') {
          msg = '❌ Your driver verification was rejected. Please re-upload valid documents.';
        } else if (verificationStatus == 'unsubmitted') {
          msg = '⚠️ Please upload your documents for verification to go online.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.accentDanger,
          ),
        );
        return;
      }
    }

    final String? error = await AuthService.updateOnlineStatus(value);
    if (!mounted) return;

    if (error != null) {
      if (error.toLowerCase().contains('unauthenticated') ||
          error.toLowerCase().contains('unauthorized')) {
        AuthService.logout();
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const LoginScreen()),
          (route) => false,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🔒 Session expired. Please log in again.'),
            backgroundColor: AppColors.accentDanger,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error going ${value ? 'online' : 'offline'}: $error'),
            backgroundColor: AppColors.accentDanger,
          ),
        );
      }
      return;
    }

    setState(() {
      _isOnline = value;
      if (_isOnline) {
        _pulseController.repeat();
        _startLocationUpdates();
      } else {
        _pulseController.stop();
        _stopLocationUpdates();
        _lastLocationTime = null;
        _lastLocationCoords = null;
        _rideTimer?.cancel();
        _isSimulatingRide = false;
        _activeRide = null;
      }
    });
  }

  Future<void> _pickImage(bool isProfile, ImageSource source) async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          if (isProfile) {
            _selectedProfilePhoto = image.path;
          } else {
            _selectedLicensePhoto = image.path;
          }
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isProfile
                    ? '📸 Profile photo selected.'
                    : '🪪 License photo selected.',
              ),
              backgroundColor: AppColors.accentSuccess,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error selecting image: $e'),
            backgroundColor: AppColors.accentDanger,
          ),
        );
      }
    }
  }

  void _showPhotoOptions(bool isProfile) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        final Color textPrimary = isDark
            ? AppColors.darkTextPrimary
            : AppColors.lightTextPrimary;
        return GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isProfile
                    ? 'Select Profile Photo'
                    : 'Select Driver\'s License Photo',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: AppColors.accentPrimary,
                ),
                title: Text(
                  'Capture Photo from Camera',
                  style: TextStyle(color: textPrimary),
                ),
                onTap: () {
                  Navigator.of(context).pop();
                  _pickImage(isProfile, ImageSource.camera);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.accentPrimary,
                ),
                title: Text(
                  'Choose from Gallery',
                  style: TextStyle(color: textPrimary),
                ),
                onTap: () {
                  Navigator.of(context).pop();
                  _pickImage(isProfile, ImageSource.gallery);
                },
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    color: AppColors.accentDanger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRecentEnquiriesSection(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color cardBorder,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'RECENT RIDES & ENQUIRIES',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            GestureDetector(
              onTap: _fetchEnquiries,
              child: Row(
                children: [
                  const Icon(
                    Icons.refresh_rounded,
                    size: 14,
                    color: AppColors.accentPrimary,
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Refresh',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accentPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoadingEnquiries && _recentEnquiries.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.accentPrimary),
              ),
            ),
          )
        else if (_recentEnquiries.isEmpty)
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.phone_missed_rounded,
                    size: 32,
                    color: textSecondary.withOpacity(0.4),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No recent ride enquiries received.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _recentEnquiries.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final enquiry = _recentEnquiries[index];
              final user = enquiry['user'] ?? {};
              final String passengerName = user['name'] ?? 'Passenger';
              final String mobileNumber = user['mobile_number'] ?? '';
              final String locationName = enquiry['location'] ?? 'Unknown location';
              final double? lat = double.tryParse(enquiry['latitude']?.toString() ?? '');
              final double? lng = double.tryParse(enquiry['longitude']?.toString() ?? '');
              
              // Parse time
              String timeStr = 'Unknown time';
              try {
                if (enquiry['created_at'] != null) {
                  final parsedDate = DateTime.parse(enquiry['created_at'].toString()).toLocal();
                  final hour = parsedDate.hour > 12 ? parsedDate.hour - 12 : (parsedDate.hour == 0 ? 12 : parsedDate.hour);
                  final ampm = parsedDate.hour >= 12 ? 'PM' : 'AM';
                  final minute = parsedDate.minute.toString().padLeft(2, '0');
                  timeStr = '$hour:$minute $ampm';
                }
              } catch (_) {}

              return GlassCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            passengerName,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                size: 12,
                                color: textSecondary.withOpacity(0.8),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                timeStr,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                size: 12,
                                color: AppColors.accentPrimary.withOpacity(0.8),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  locationName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: textSecondary,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (lat != null && lng != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Coords: ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                              style: TextStyle(
                                fontSize: 9,
                                color: textSecondary.withOpacity(0.6),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Action buttons
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (mobileNumber.isNotEmpty) ...[
                          IconButton(
                            onPressed: () => _callPassenger(mobileNumber),
                            icon: const Icon(Icons.phone_rounded, color: AppColors.accentPrimary),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.accentPrimary.withOpacity(0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.all(8),
                            ),
                            tooltip: 'Call Passenger',
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (lat != null && lng != null)
                          IconButton(
                            onPressed: () => _launchNavigation(lat, lng),
                            icon: const Icon(Icons.navigation_rounded, color: AppColors.accentSecondary),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.accentSecondary.withOpacity(0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.all(8),
                            ),
                            tooltip: 'Navigate to Passenger',
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildDriverProfileCard(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color cardBorder,
  ) {
    final user = AuthService.currentUser;
    final bool completed = _hasCompleteProfile();

    if (completed && !_isEditingProfile) {
      return GlassCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundImage:
                  (user?['profile_photo']?.toString().startsWith('http') ??
                      false)
                  ? NetworkImage(user?['profile_photo'] ?? '') as ImageProvider
                  : FileImage(File(user?['profile_photo'] ?? '')),
              backgroundColor: isDark
                  ? AppColors.darkInputBorder
                  : AppColors.lightInputBorder,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user?['name'] ?? 'Driver Name',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildVerificationBadge(user?['driver_verification_status']),
                      Text(
                        _getVerificationSubtitle(user?['driver_verification_status']),
                        style: TextStyle(fontSize: 11, color: textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: () {
                setState(() {
                  _selectedProfilePhoto = user?['profile_photo'];
                  _selectedLicensePhoto = user?['drivers_license_photo'];
                  _isEditingProfile = true;
                });
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkCardBorder
                        : AppColors.lightCardBorder,
                    width: 1.0,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: textSecondary,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Edit',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) => Dialog(
                    backgroundColor: Colors.transparent,
                    child: GlassCard(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child:
                                (user?['drivers_license_photo']
                                        ?.toString()
                                        .startsWith('http') ??
                                    false)
                                ? Image.network(
                                    user?['drivers_license_photo'] ?? '',
                                  )
                                : Image.file(
                                    File(user?['drivers_license_photo'] ?? ''),
                                  ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Driver\'s License Document',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkCardBorder
                        : AppColors.lightCardBorder,
                    width: 1.0,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.badge_outlined,
                      size: 16,
                      color: AppColors.accentPrimary,
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'License',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                color: Colors.orange,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                _isEditingProfile ? 'Edit Driver Profile' : 'Complete Driver Profile',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Please upload your profile photo and driver\'s license photo to activate your driver status.',
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Profile Photo: 1:1 aspect ratio
              SizedBox(
                width: 90,
                height: 90,
                child: GestureDetector(
                  onTap: () => _showPhotoOptions(true),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkInputBg
                          : AppColors.lightInputBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _selectedProfilePhoto != null
                            ? AppColors.accentSuccess
                            : (isDark
                                  ? AppColors.darkInputBorder
                                  : AppColors.lightInputBorder),
                      ),
                    ),
                    child: _selectedProfilePhoto != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: _selectedProfilePhoto!.startsWith('http')
                                ? Image.network(
                                    _selectedProfilePhoto!,
                                    fit: BoxFit.cover,
                                  )
                                : Image.file(
                                    File(_selectedProfilePhoto!),
                                    fit: BoxFit.cover,
                                  ),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.camera_alt_outlined,
                                size: 24,
                                color: textSecondary,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Profile',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Driver's License Photo: standard card aspect ratio (1.586)
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1.586,
                  child: GestureDetector(
                    onTap: () => _showPhotoOptions(false),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.darkInputBg
                            : AppColors.lightInputBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _selectedLicensePhoto != null
                              ? AppColors.accentSuccess
                              : (isDark
                                    ? AppColors.darkInputBorder
                                    : AppColors.lightInputBorder),
                        ),
                      ),
                      child: _selectedLicensePhoto != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: _selectedLicensePhoto!.startsWith('http')
                                  ? Image.network(
                                      _selectedLicensePhoto!,
                                      fit: BoxFit.cover,
                                    )
                                  : Image.file(
                                      File(_selectedLicensePhoto!),
                                      fit: BoxFit.cover,
                                    ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.badge_outlined,
                                  size: 24,
                                  color: textSecondary,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'License Photo',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (_isEditingProfile) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSubmittingProfile
                        ? null
                        : () {
                            setState(() {
                              _selectedProfilePhoto = null;
                              _selectedLicensePhoto = null;
                              _isEditingProfile = false;
                            });
                          },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(
                        color: isDark
                            ? AppColors.darkCardBorder
                            : AppColors.lightCardBorder,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: textSecondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: ElevatedButton(
                  onPressed:
                      (_selectedProfilePhoto == null ||
                          _selectedLicensePhoto == null ||
                          _isSubmittingProfile)
                      ? null
                      : _submitDriverProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentPrimary,
                    disabledBackgroundColor: AppColors.textMuted.withOpacity(0.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: _isSubmittingProfile
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _isEditingProfile ? 'Save Changes' : 'Submit Driver Profile',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _submitDriverProfile() async {
    if (_selectedProfilePhoto == null || _selectedLicensePhoto == null) return;

    setState(() {
      _isSubmittingProfile = true;
    });

    final user = AuthService.currentUser;
    if (user == null) return;

    final String? error = await AuthService.updateProfile(
      user['name'] ?? '',
      user['email'] ?? '',
      user['mobile_number'] ?? '',
      profilePhoto: _selectedProfilePhoto,
      driversLicensePhoto: _selectedLicensePhoto,
    );

    setState(() {
      _isSubmittingProfile = false;
    });

    if (error == null) {
      setState(() {
        _selectedProfilePhoto = null;
        _selectedLicensePhoto = null;
        _isEditingProfile = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎉 Driver Profile completed and verified!'),
            backgroundColor: AppColors.accentSuccess,
          ),
        );
      }
    } else {
      if (mounted) {
        if (error.toLowerCase().contains('unauthenticated') ||
            error.toLowerCase().contains('unauthorized')) {
          AuthService.logout();
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const LoginScreen()),
            (route) => false,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ Session expired. Please log in again.'),
              backgroundColor: AppColors.accentDanger,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('❌ Error updating profile: $error'),
              backgroundColor: AppColors.accentDanger,
            ),
          );
        }
      }
    }
  }

  void _acceptRide(Map<String, dynamic> request) {
    setState(() {
      _activeRide = request;
      _isSimulatingRide = true;
      _rideProgress = 0.0;
      _mockRequests.removeWhere((r) => r['id'] == request['id']);
    });

    // Simulate travel progress
    _rideTimer = Timer.periodic(const Duration(milliseconds: 150), (timer) {
      if (!mounted) return;
      setState(() {
        if (_rideProgress < 1.0) {
          _rideProgress += 0.05;
        } else {
          _completeActiveRide();
          timer.cancel();
        }
      });
    });
  }

  void _completeActiveRide() {
    if (_activeRide == null) return;
    setState(() {
      _todayEarnings += _activeRide!['fare'];
      _completedRides += 1;
      _recentRides.insert(0, {
        'time': 'Just now',
        'pickup': _activeRide!['pickup'],
        'dropoff': _activeRide!['dropoff'],
        'fare': _activeRide!['fare'],
      });
      _activeRide = null;
      _isSimulatingRide = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          '🎉 Ride completed successfully! Fare added to earnings.',
        ),
        backgroundColor: AppColors.accentSuccess,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final Color cardBorder = isDark
        ? AppColors.darkCardBorder
        : AppColors.lightCardBorder;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Page Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Driver Panel',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                // Online Switch
                Row(
                  children: [
                    Text(
                      _isOnline ? 'ONLINE' : 'OFFLINE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _isOnline
                            ? AppColors.accentSuccess
                            : textSecondary,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch(
                      value: _isOnline,
                      onChanged: _toggleOnline,
                      activeColor: AppColors.accentSuccess,
                    ),
                  ],
                ),
              ],
            ),
            if (_isOnline) ...[
              const SizedBox(height: 12),
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.accentSuccess.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.accentSuccess.withOpacity(0.15),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accentSuccess.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        return Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: AppColors.accentSuccess,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.accentSuccess.withOpacity(0.6),
                                blurRadius: 4 + 8 * _pulseController.value,
                                spreadRadius: 1 + 3 * _pulseController.value,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'LIVE TRACKING ACTIVE',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.accentSuccess,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const Spacer(),
                              if (_lastLocationTime != null)
                                Text(
                                  _lastLocationTime!,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: textSecondary,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _lastLocationCoords ?? 'Locating GPS...',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            _buildDriverProfileCard(
              isDark,
              textPrimary,
              textSecondary,
              cardBorder,
            ),
            const SizedBox(height: 20),
            _buildVehicleSelector(
              isDark,
              textPrimary,
              textSecondary,
              cardBorder,
            ),
            const SizedBox(height: 20),



            // Earnings Stats Cards Grid
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    title: 'Earnings',
                    value: '₹${_todayEarnings.toStringAsFixed(0)}',
                    color: AppColors.accentPrimary,
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    title: 'Rides Done',
                    value: '$_completedRides',
                    color: AppColors.accentSecondary,
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    title: 'Hours On',
                    value: '${_hoursOnline.toStringAsFixed(1)}h',
                    color: AppColors.accentSuccess,
                    isDark: isDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _buildRecentEnquiriesSection(isDark, textPrimary, textSecondary, cardBorder),
            const SizedBox(height: 24),

            // Active Ride simulation panel
            if (_isSimulatingRide && _activeRide != null) ...[
              Text(
                'ACTIVE RIDE IN PROGRESS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: textSecondary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 12),
              GlassCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _activeRide!['passenger'],
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                        Text(
                          '₹${_activeRide!['fare'].toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.accentSuccess,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildRouteIndicator(
                      _activeRide!['pickup'],
                      _activeRide!['dropoff'],
                      textPrimary,
                      textSecondary,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Ride Progress',
                          style: TextStyle(fontSize: 12, color: textSecondary),
                        ),
                        Text(
                          '${(_rideProgress * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _rideProgress,
                        backgroundColor: cardBorder,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.accentSuccess,
                        ),
                        minHeight: 8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],



            // Recent Completed Rides Section
            Text(
              'RECENT RIDES',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              padding: EdgeInsets.zero,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _recentRides.length,
                separatorBuilder: (context, index) =>
                    Divider(color: cardBorder, height: 1),
                itemBuilder: (context, index) {
                  final ride = _recentRides[index];
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    ride['time'],
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.check_circle,
                                    color: AppColors.accentSuccess,
                                    size: 14,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${ride['pickup']} ➔ ${ride['dropoff']}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: textPrimary,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹${ride['fare'].toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required Color color,
    required bool isDark,
  }) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
      child: Column(
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: AppColors.textMuted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteIndicator(
    String pickup,
    String dropoff,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Row(
      children: [
        Column(
          children: [
            const Icon(
              Icons.circle_outlined,
              size: 12,
              color: AppColors.accentPrimary,
            ),
            Container(width: 1, height: 18, color: AppColors.textMuted),
            const Icon(
              Icons.location_on_outlined,
              size: 14,
              color: AppColors.accentSecondary,
            ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pickup,
                style: TextStyle(
                  fontSize: 12,
                  color: textSecondary,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                dropoff,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVehicleSelector(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color cardBorder,
  ) {
    final user = AuthService.currentUser;
    final List<dynamic> vehicles = user?['vehicles'] ?? [];
    final dynamic selectedId = user?['selected_vehicle_id'];



    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'VEHICLE DETAILS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMuted,
                  letterSpacing: 0.5,
                ),
              ),
              GestureDetector(
                onTap: _showAddVehicleDialog,
                child: Row(
                  children: [
                    const Icon(
                      Icons.add_circle_outline,
                      size: 14,
                      color: AppColors.accentPrimary,
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'Add Vehicle',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.accentPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (vehicles.isEmpty) ...[
            Text(
              'No vehicle added yet. You must add and select a vehicle to go online.',
              style: TextStyle(fontSize: 13, color: textSecondary),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _showAddVehicleDialog,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Your First Vehicle'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedId?.toString(),
                      hint: Text(
                        'Select active vehicle',
                        style: TextStyle(color: textSecondary, fontSize: 14),
                      ),
                      dropdownColor: isDark
                          ? AppColors.darkCardBg
                          : AppColors.lightCardBg,
                      isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down),
                      items: vehicles.map<DropdownMenuItem<String>>((vehicle) {
                        final String makeStr = vehicle['make'] ?? '';
                        final String capacityStr =
                            vehicle['capacity']?.toString() ?? '';
                        final String label =
                            (makeStr.isNotEmpty ? '$makeStr ' : '') +
                            '${vehicle['model']} (${vehicle['number_plate']})' +
                            (capacityStr.isNotEmpty
                                ? ' - $capacityStr seats'
                                : '');
                        return DropdownMenuItem<String>(
                          value: vehicle['id']?.toString(),
                          child: Text(
                            label,
                            style: TextStyle(color: textPrimary, fontSize: 14),
                          ),
                        );
                      }).toList(),
                      onChanged: (String? value) {
                        if (value != null) {
                          _selectVehicle(value);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),

          ],
        ],
      ),
    );
  }

  void _showAddVehicleDialog() {
    final makeController = TextEditingController();
    final modelController = TextEditingController();
    final plateController = TextEditingController();
    final capacityController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (context) {
        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        final Color dialogBg = isDark
            ? AppColors.darkCardBg
            : AppColors.lightCardBg;
        final Color textPrimary = isDark
            ? AppColors.darkTextPrimary
            : AppColors.lightTextPrimary;
        final Color textSecondary = isDark
            ? AppColors.darkTextSecondary
            : AppColors.lightTextSecondary;
        final Color inputBg = isDark
            ? AppColors.darkInputBg
            : AppColors.lightInputBg;
        final Color inputBorder = isDark
            ? AppColors.darkInputBorder
            : AppColors.lightInputBorder;

        return AlertDialog(
          backgroundColor: dialogBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark
                  ? AppColors.darkCardBorder
                  : AppColors.lightCardBorder,
            ),
          ),
          title: Text(
            'Add Vehicle',
            style: TextStyle(fontWeight: FontWeight.bold, color: textPrimary),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'VEHICLE MAKE / BRAND',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: makeController,
                    style: TextStyle(color: textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'e.g. Maruti Suzuki, Honda, Toyota',
                      fillColor: inputBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: inputBorder),
                      ),
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 14),

                  Text(
                    'VEHICLE MODEL / NAME',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: modelController,
                    style: TextStyle(color: textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'e.g. Swift Dzire, Activa 6G',
                      fillColor: inputBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: inputBorder),
                      ),
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 14),

                  Text(
                    'VEHICLE NUMBER PLATE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: plateController,
                    style: TextStyle(color: textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'e.g. KA-01-EF-1234',
                      fillColor: inputBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: inputBorder),
                      ),
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 14),

                  Text(
                    'SEATING CAPACITY',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: capacityController,
                    style: TextStyle(color: textPrimary, fontSize: 14),
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: 'e.g. 4, 7, 2',
                      fillColor: inputBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: inputBorder),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Required';
                      final val = int.tryParse(v);
                      if (val == null || val <= 0)
                        return 'Enter valid capacity';
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel', style: TextStyle(color: textSecondary)),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState?.validate() == true) {
                  _addVehicle(
                    modelController.text,
                    plateController.text,
                    makeController.text,
                    int.parse(capacityController.text),
                  );
                  Navigator.of(context).pop();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'Add',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _addVehicle(
    String model,
    String plate,
    String make,
    int capacity,
  ) async {
    final String? error = await AuthService.addVehicle(
      model,
      plate,
      make,
      capacity,
    );

    if (error == null) {
      setState(() {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎉 Vehicle added successfully!'),
            backgroundColor: AppColors.accentSuccess,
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

  Future<void> _selectVehicle(dynamic vehicleId) async {
    final String? error = await AuthService.selectVehicle(vehicleId);

    if (error == null) {
      setState(() {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Active vehicle updated.'),
            backgroundColor: AppColors.accentPrimary,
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

  Widget _buildVerificationBadge(String? status) {
    final String label = status == 'verified'
        ? 'VERIFIED DRIVER'
        : status == 'pending'
            ? 'PENDING VERIFICATION'
            : status == 'rejected'
                ? 'REJECTED DOCUMENTS'
                : 'UNSUBMITTED DOCUMENTS';

    final Color color = status == 'verified'
        ? AppColors.accentSuccess
        : status == 'pending'
            ? Colors.orange
            : status == 'rejected'
                ? AppColors.accentDanger
                : AppColors.textMuted;

    final IconData icon = status == 'verified'
        ? Icons.check_circle_outline
        : status == 'pending'
            ? Icons.history_toggle_off_rounded
            : status == 'rejected'
                ? Icons.cancel_outlined
                : Icons.help_outline_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 10,
            color: color,
          ),
          const SizedBox(width: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _getVerificationSubtitle(String? status) {
    if (status == 'verified') {
      return 'Ready to Drive';
    } else if (status == 'pending') {
      return 'Awaiting admin review';
    } else if (status == 'rejected') {
      return 'Rejected - edit profile to fix';
    } else {
      return 'Complete profile to submit';
    }
  }
}
