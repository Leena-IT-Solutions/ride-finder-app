import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_card.dart';
import '../services/auth_service.dart';
import '../services/location_service.dart';
import 'map_picker_screen.dart';

class AddStopScreen extends StatefulWidget {
  const AddStopScreen({super.key});

  @override
  State<AddStopScreen> createState() => _AddStopScreenState();
}

class _AddStopScreenState extends State<AddStopScreen> {
  final _formKey = GlobalKey<FormState>();
  
  final _nameController = TextEditingController();
  final _cityController = TextEditingController();
  final _latController = TextEditingController();
  final _lngController = TextEditingController();
  
  String _selectedType = 'bus';
  String _selectedStatus = 'active';
  
  bool _isSubmitting = false;
  bool _isLocating = false;
  String _mapsPlatform = 'leaflet';

  @override
  void initState() {
    super.initState();
    _loadMapConfig();
  }

  void _loadMapConfig() async {
    final config = await AuthService.fetchConfig();
    if (mounted) {
      setState(() {
        _mapsPlatform = config['maps_platform'] ?? 'leaflet';
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  /// Option 2: Select current location
  void _useCurrentLocation() async {
    setState(() {
      _isLocating = true;
    });
    try {
      final locData = await LocationService.getCurrentLocation();
      if (!mounted) return;

      if (locData['status'] == 'success') {
        final double? lat = double.tryParse(locData['latitude'] ?? '');
        final double? lng = double.tryParse(locData['longitude'] ?? '');
        
        if (lat != null && lng != null) {
          _latController.text = lat.toStringAsFixed(6);
          _lngController.text = lng.toStringAsFixed(6);
          
          // Reverse geocode to get the city locality
          final resolvedCity = await LocationService.getCityFromCoordinates(lat, lng);
          if (!mounted) return;
          _cityController.text = resolvedCity;
          
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Current location coordinates loaded successfully!')),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(locData['address'] ?? 'Could not fetch current coordinates.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  /// Option 3: Select on Map Picker Screen
  void _selectOnMap() async {
    // Get initial coordinates
    double initLat = double.tryParse(_latController.text) ?? 12.971598; // Bangalore default fallback
    double initLng = double.tryParse(_lngController.text) ?? 77.594566;

    final pickedLatLng = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (context) => MapPickerScreen(
          initialCenter: LatLng(initLat, initLng),
          mapsPlatform: _mapsPlatform,
        ),
      ),
    );

    if (!mounted) return;

    if (pickedLatLng != null) {
      _latController.text = pickedLatLng.latitude.toStringAsFixed(6);
      _lngController.text = pickedLatLng.longitude.toStringAsFixed(6);
      
      setState(() {
        _isLocating = true;
      });
      try {
        final resolvedCity = await LocationService.getCityFromCoordinates(pickedLatLng.latitude, pickedLatLng.longitude);
        if (!mounted) return;
        _cityController.text = resolvedCity;
      } catch (_) {}
      
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  /// Submit the form
  void _submitForm() async {
    if (!_formKey.currentState!.validate()) return;
    
    final double? lat = double.tryParse(_latController.text);
    final double? lng = double.tryParse(_lngController.text);
    
    if (lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter valid numeric latitude and longitude coordinates.')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final error = await AuthService.addStop({
      'name': _nameController.text.trim(),
      'type': _selectedType,
      'city': _cityController.text.trim(),
      'latitude': lat,
      'longitude': lng,
      'status': _selectedStatus,
    });

    if (mounted) {
      setState(() {
        _isSubmitting = false;
      });

      if (error == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stop location created successfully!'),
            backgroundColor: AppColors.accentSuccess,
          ),
        );
        Navigator.of(context).pop(true); // Return success to parent
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: AppColors.accentDanger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    
    final Color textPrimary = isDark ? Colors.white : Colors.black87;
    final Color textSecondary = isDark ? Colors.white60 : Colors.black54;
    final Color inputBg = isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03);
    final Color inputBorder = isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.08);

    return GlassBackground(
      child: SafeArea(
        child: Column(
          children: [
                // Top Custom Header (Back button + Title)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back, color: textPrimary),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Add Stop Location',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                
                // Form content
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Fill details to add a transit point to the database',
                            style: TextStyle(fontSize: 13, color: textSecondary),
                          ),
                          const SizedBox(height: 20),
                          
                          // Stop Name field
                          Text(
                            'STOP NAME',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textSecondary, letterSpacing: 0.5),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _nameController,
                            style: TextStyle(color: textPrimary),
                            decoration: _buildInputDecoration(
                              hint: 'Enter stop name (e.g. Indiranagar Metro)',
                              icon: Icons.storefront_rounded,
                              bg: inputBg,
                              borderCol: inputBorder,
                              isDark: isDark,
                            ),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return 'Stop name is required';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 18),

                          // Transit Category Selector (horizontal visual cards)
                          Text(
                            'TRANSIT TYPE',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textSecondary, letterSpacing: 0.5),
                          ),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _buildTypeOption('bus', Icons.directions_bus, Colors.deepPurpleAccent),
                                _buildTypeOption('auto', Icons.electric_rickshaw, Colors.orange),
                                _buildTypeOption('taxi', Icons.local_taxi, Colors.teal),
                                _buildTypeOption('parking', Icons.local_parking, Colors.blue),
                                _buildTypeOption('train', Icons.train, Colors.redAccent),
                                _buildTypeOption('metro', Icons.subway, Colors.green),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          // City field
                          Text(
                            'CITY',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textSecondary, letterSpacing: 0.5),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _cityController,
                            style: TextStyle(color: textPrimary),
                            decoration: _buildInputDecoration(
                              hint: 'City locality name (e.g. Bengaluru)',
                              icon: Icons.location_city_rounded,
                              bg: inputBg,
                              borderCol: inputBorder,
                              isDark: isDark,
                            ),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return 'City name is required';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 18),

                          // LOCATION SELECTOR OPTIONS (1, 2, 3)
                          Text(
                            'LOCATION SETTINGS',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textSecondary, letterSpacing: 0.5),
                          ),
                          const SizedBox(height: 8),
                          
                          Row(
                            children: [
                              // Option 2: Use Current Location
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _isLocating ? null : _useCurrentLocation,
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: AppColors.accentPrimary.withOpacity(0.5)),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  icon: _isLocating 
                                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                      : const Icon(Icons.gps_fixed_rounded, size: 16, color: AppColors.accentPrimary),
                                  label: const Text(
                                    'Current Location',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accentPrimary),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              // Option 3: Choose on Map
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _isLocating ? null : _selectOnMap,
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: AppColors.accentSecondary.withOpacity(0.5)),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  icon: const Icon(Icons.map_rounded, size: 16, color: AppColors.accentSecondary),
                                  label: const Text(
                                    'Select on Map',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accentSecondary),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Option 1: Manual Coordinates
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'LATITUDE',
                                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: textSecondary, letterSpacing: 0.5),
                                    ),
                                    const SizedBox(height: 4),
                                    TextFormField(
                                      controller: _latController,
                                      style: TextStyle(color: textPrimary),
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      decoration: _buildInputDecoration(
                                        hint: 'e.g. 12.9715',
                                        icon: Icons.north,
                                        bg: inputBg,
                                        borderCol: inputBorder,
                                        isDark: isDark,
                                      ),
                                      validator: (val) {
                                        if (val == null || val.trim().isEmpty) return 'Required';
                                        if (double.tryParse(val) == null) return 'Invalid numeric';
                                        return null;
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'LONGITUDE',
                                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: textSecondary, letterSpacing: 0.5),
                                    ),
                                    const SizedBox(height: 4),
                                    TextFormField(
                                      controller: _lngController,
                                      style: TextStyle(color: textPrimary),
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      decoration: _buildInputDecoration(
                                        hint: 'e.g. 77.5945',
                                        icon: Icons.east,
                                        bg: inputBg,
                                        borderCol: inputBorder,
                                        isDark: isDark,
                                      ),
                                      validator: (val) {
                                        if (val == null || val.trim().isEmpty) return 'Required';
                                        if (double.tryParse(val) == null) return 'Invalid numeric';
                                        return null;
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          // Status Selector (Active, Maintenance, Inactive)
                          Text(
                            'STOP STATUS',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textSecondary, letterSpacing: 0.5),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _buildStatusButton('active', 'Active', AppColors.accentSuccess),
                              const SizedBox(width: 8),
                              _buildStatusButton('maintenance', 'Maintenance', Colors.orange),
                              const SizedBox(width: 8),
                              _buildStatusButton('inactive', 'Inactive', AppColors.accentDanger),
                            ],
                          ),
                          const SizedBox(height: 36),

                          // Submit Action Button
                          ElevatedButton(
                            onPressed: _isSubmitting ? null : _submitForm,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accentPrimary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                    ),
                                  )
                                : const Text(
                                    'Save Stop Location',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
  }
  /// Helper to build type cards
  Widget _buildTypeOption(String type, IconData icon, Color color) {
    final bool isSelected = _selectedType == type;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    
    return SizedBox(
      width: 78,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedType = type;
          });
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected 
                ? color.withOpacity(0.12) 
                : (isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03)),
            border: Border.all(
              color: isSelected ? color.withOpacity(0.7) : (isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.08)),
              width: isSelected ? 1.5 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? color : (isDark ? Colors.white60 : Colors.black54), size: 20),
              const SizedBox(height: 4),
              Text(
                type.toUpperCase(),
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? color : (isDark ? Colors.white60 : Colors.black54),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  /// Helper to build status toggle buttons
  Widget _buildStatusButton(String status, String label, Color color) {
    final bool isSelected = _selectedStatus == status;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedStatus = status;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected 
                ? color.withOpacity(0.12) 
                : (isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03)),
            border: Border.all(
              color: isSelected ? color.withOpacity(0.7) : (isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.08)),
              width: isSelected ? 1.5 : 1,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? color : (isDark ? Colors.white60 : Colors.black54),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Form input decoration helper
  InputDecoration _buildInputDecoration({
    required String hint,
    required IconData icon,
    required Color bg,
    required Color borderCol,
    required bool isDark,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: isDark ? Colors.white30 : Colors.black38, fontSize: 13),
      prefixIcon: Icon(icon, size: 18, color: isDark ? Colors.white30 : Colors.black38),
      filled: true,
      fillColor: bg,
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderCol, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.accentPrimary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.accentDanger, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.accentDanger, width: 1.5),
      ),
      errorStyle: const TextStyle(fontSize: 10, color: AppColors.accentDanger),
    );
  }
}
