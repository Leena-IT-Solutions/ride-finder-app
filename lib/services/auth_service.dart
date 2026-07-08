import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiConfig {
  static const String baseUrl = 'https://ride.infoleena.com/api';
}

class AuthService {
  static String? _token;
  static Map<String, dynamic>? _currentUser;

  static String? get token => _token;
  static Map<String, dynamic>? get currentUser => _currentUser;
  static bool get isAuthenticated => _token != null;

  /// Helper to update and persist current user with defensive merging of vehicle info
  static Future<void> updateCurrentUser(Map<String, dynamic>? newUser) async {
    if (newUser != null && _currentUser != null) {
      // If the incoming user object does not have 'vehicles' but the current one does, preserve it.
      if (!newUser.containsKey('vehicles') || newUser['vehicles'] == null || (newUser['vehicles'] as List).isEmpty) {
        if (_currentUser!.containsKey('vehicles') && _currentUser!['vehicles'] != null && (_currentUser!['vehicles'] as List).isNotEmpty) {
          newUser['vehicles'] = _currentUser!['vehicles'];
        }
      }
      // Similarly preserve selected_vehicle_id if not present
      if (!newUser.containsKey('selected_vehicle_id') || newUser['selected_vehicle_id'] == null) {
        if (_currentUser!.containsKey('selected_vehicle_id') && _currentUser!['selected_vehicle_id'] != null) {
          newUser['selected_vehicle_id'] = _currentUser!['selected_vehicle_id'];
        }
      }
    }
    _currentUser = newUser;
    final prefs = await SharedPreferences.getInstance();
    if (_currentUser != null) {
      await prefs.setString('current_user', jsonEncode(_currentUser));
    } else {
      await prefs.remove('current_user');
    }
  }

  /// Load session credentials from disk
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
    final userStr = prefs.getString('current_user');
    if (userStr != null) {
      try {
        _currentUser = jsonDecode(userStr);
      } catch (e) {
        _currentUser = null;
      }
    }
  }

  /// Fetch maps configuration from the backend api settings
  static Future<Map<String, dynamic>> fetchConfig() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/config'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return {
      'maps_platform': 'leaflet',
      'google_maps_api_key': '',
    };
  }

  /// Perform API Sign In
  static Future<String?> login(String identifier, String password) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/login'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'identifier': identifier,
          'password': password,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        _token = data['access_token'];
        await updateCurrentUser(data['user']);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('auth_token', _token!);
        return null; // No error
      } else {
        if (data['errors'] != null && data['errors']['identifier'] != null) {
          return data['errors']['identifier'][0];
        }
        return data['message'] ?? 'Login failed. Please check credentials.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Perform API Sign Up
  static Future<String?> register(String name, String mobileNumber, String? email, String password) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/register'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'name': name,
          'mobile_number': mobileNumber,
          'email': email,
          'password': password,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201) {
        _token = data['access_token'];
        await updateCurrentUser(data['user']);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('auth_token', _token!);
        return null; // No error
      } else {
        if (data['errors'] != null) {
          final errors = data['errors'] as Map<String, dynamic>;
          final firstKey = errors.keys.first;
          return errors[firstKey][0];
        }
        return data['message'] ?? 'Registration failed.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Perform API Logout
  static Future<void> logout() async {
    if (_token != null) {
      try {
        await http.post(
          Uri.parse('${ApiConfig.baseUrl}/logout'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'Authorization': 'Bearer $_token',
          },
        );
      } catch (_) {}
    }

    _token = null;
    await updateCurrentUser(null);

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
  }

  /// Request OTP code for password reset
  static Future<String?> requestOtp(String identifier) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/forgot-password'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'identifier': identifier,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        return null; // Success
      } else {
        if (data['errors'] != null && data['errors']['identifier'] != null) {
          return data['errors']['identifier'][0];
        }
        return data['message'] ?? 'Failed to send OTP code.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Reset password using OTP
  static Future<String?> resetPassword(String identifier, String otp, String password) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/reset-password'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'identifier': identifier,
          'otp': otp,
          'password': password,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        return null; // Success
      } else {
        if (data['errors'] != null) {
          final errors = data['errors'] as Map<String, dynamic>;
          final firstKey = errors.keys.first;
          return errors[firstKey][0];
        }
        return data['message'] ?? 'Failed to reset password.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Update user profile details
  static Future<String?> updateProfile(
    String name,
    String email,
    String mobileNumber, {
    List<dynamic>? roles,
    List<dynamic>? vehicles,
    String? selectedVehicleId,
    String? profilePhoto,
    String? driversLicensePhoto,
  }) async {
    try {
      final Map<String, dynamic> bodyPayload = {
        'name': name,
        'email': email,
        'mobile_number': mobileNumber,
      };
      if (roles != null) {
        bodyPayload['roles'] = roles;
      }
      if (vehicles != null) {
        bodyPayload['vehicles'] = vehicles;
      }
      if (selectedVehicleId != null) {
        bodyPayload['selected_vehicle_id'] = selectedVehicleId;
      }
      if (profilePhoto != null) {
        if (profilePhoto.startsWith('http')) {
          bodyPayload['profile_photo'] = profilePhoto;
        } else {
          final File file = File(profilePhoto);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            bodyPayload['profile_photo'] = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          }
        }
      }
      if (driversLicensePhoto != null) {
        if (driversLicensePhoto.startsWith('http')) {
          bodyPayload['drivers_license_photo'] = driversLicensePhoto;
        } else {
          final File file = File(driversLicensePhoto);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            bodyPayload['drivers_license_photo'] = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          }
        }
      }

      print('updateProfile Token: $_token');
      print('updateProfile Payload: $bodyPayload');
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/user'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode(bodyPayload),
      );

      print('updateProfile Response Status: ${response.statusCode}');
      print('updateProfile Response Body: ${response.body}');
      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        await updateCurrentUser(data['user']);
        return null; // Success
      } else {
        if (data['errors'] != null) {
          final errors = data['errors'] as Map<String, dynamic>;
          final firstKey = errors.keys.first;
          return errors[firstKey][0];
        }
        return data['message'] ?? 'Failed to update profile.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Add a vehicle for the driver
  static Future<String?> addVehicle(String model, String numberPlate, String make, int capacity) async {
    try {
      final Map<String, dynamic> bodyPayload = {
        'make': make,
        'model': model,
        'number_plate': numberPlate,
        'capacity': capacity,
      };
      print('addVehicle Token: $_token');
      print('addVehicle Payload: $bodyPayload');
      
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/vehicles'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode(bodyPayload),
      );

      print('addVehicle Response Status: ${response.statusCode}');
      print('addVehicle Response Body: ${response.body}');
      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        await updateCurrentUser(data['user']);
        return null; // Success
      } else {
        return data['message'] ?? 'Failed to add vehicle.';
      }
    } catch (e) {
      print('addVehicle Exception: $e');
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Update driver online/offline status in the database
  static Future<String?> updateOnlineStatus(bool isOnline) async {
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/user/online-status'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'is_online': isOnline,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        await updateCurrentUser(data['user']);
        return null; // Success
      } else {
        return data['message'] ?? 'Failed to update online status.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Select active vehicle
  static Future<String?> selectVehicle(dynamic vehicleId) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/user/vehicles/$vehicleId/select'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        await updateCurrentUser(data['user']);
        return null; // Success
      } else {
        return data['message'] ?? 'Failed to update active vehicle.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Update user account password
  static Future<String?> updatePassword(String currentPassword, String newPassword) async {
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/user/password'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'current_password': currentPassword,
          'new_password': newPassword,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        return null; // Success
      } else {
        if (data['errors'] != null) {
          final errors = data['errors'] as Map<String, dynamic>;
          final firstKey = errors.keys.first;
          return errors[firstKey][0];
        }
        return data['message'] ?? 'Failed to update password.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Delete user account permanently
  static Future<String?> deleteAccount() async {
    try {
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/user'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        _token = null;
        await updateCurrentUser(null);
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('auth_token');
        return null; // Success
      } else {
        return data['message'] ?? 'Failed to delete account.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Refresh current user profile details from database
  static Future<String?> refreshProfile() async {
    if (_token == null) return 'Not authenticated';
    try {
      print('refreshProfile Token: $_token');
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/user'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );

      print('refreshProfile Response Status: ${response.statusCode}');
      print('refreshProfile Response Body: ${response.body}');
      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        await updateCurrentUser(data);
        return null; // Success
      } else {
        return data['message'] ?? 'Failed to refresh profile.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Update user location coordinates and address string on the server
  static Future<String?> updateLocation(double? latitude, double? longitude, String currentLocation) async {
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/user/location'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
          'current_location': currentLocation,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        await updateCurrentUser(data['user']);
        return null; // Success
      } else {
        if (data['errors'] != null) {
          final errors = data['errors'] as Map<String, dynamic>;
          final firstKey = errors.keys.first;
          return errors[firstKey][0];
        }
        return data['message'] ?? 'Failed to update location.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Fetch list of stops filtered by type and sorted by distance
  static Future<List<dynamic>> fetchStops(double lat, double lng, String category) async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/stops?latitude=$lat&longitude=$lng&type=$category'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          return data['data'] as List<dynamic>;
        }
      }
    } catch (_) {}
    return [];
  }

  /// Fetch active online drivers and their selected vehicle details within search radius
  static Future<List<dynamic>> fetchActiveDrivers(double lat, double lng) async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/drivers/active?latitude=$lat&longitude=$lng'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          return data['data'] as List<dynamic>;
        }
      }
    } catch (_) {}
    return [];
  }

  /// Add a new stop location (Admins and Managers only)
  static Future<String?> addStop(Map<String, dynamic> stopData) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/stops'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode(stopData),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201) {
        return null; // Success
      } else {
        if (data['errors'] != null) {
          final errors = data['errors'] as Map<String, dynamic>;
          final firstKey = errors.keys.first;
          return errors[firstKey][0];
        }
        return data['message'] ?? 'Failed to create stop location.';
      }
    } catch (e) {
      return 'Could not connect to the server. Please check your connection.';
    }
  }

  /// Log a ride enquiry (called by user when dialing driver)
  static Future<String?> logEnquiry({
    required int driverId,
    double? latitude,
    double? longitude,
    String? location,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/ride-enquiries'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'driver_id': driverId,
          if (latitude != null) 'latitude': latitude,
          if (longitude != null) 'longitude': longitude,
          if (location != null) 'location': location,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201) {
        return null; // Success
      } else {
        return data['message'] ?? 'Failed to log enquiry.';
      }
    } catch (e) {
      return 'Connection error logging enquiry.';
    }
  }

  /// Fetch recent ride enquiries for driver
  static Future<List<dynamic>> fetchRecentEnquiries() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/ride-enquiries/recent'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $_token',
        },
      );
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          return data['data'] as List<dynamic>;
        }
      }
    } catch (_) {}
    return [];
  }
}
