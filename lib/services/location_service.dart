import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geo;

class LocationService {
  /// Request permissions and get current location coordinates and address name.
  static Future<Map<String, String>> getCurrentLocation() async {
    try {
      bool serviceEnabled;
      LocationPermission permission;

      // Test if location services are enabled.
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return {'status': 'disabled', 'address': 'Location Services Disabled'};
      }

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return {'status': 'denied', 'address': 'Location Permission Denied'};
        }
      }
      
      if (permission == LocationPermission.deniedForever) {
        return {'status': 'denied_forever', 'address': 'Permission Denied Forever'};
      } 

      // Get current coordinates with fallback
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 10), // Set to 10 seconds for indoor stability
          ),
        );
      } catch (e) {
        if (kDebugMode) {
          print("getCurrentPosition failed: $e. Falling back to getLastKnownPosition...");
        }
        try {
          position = await Geolocator.getLastKnownPosition();
        } catch (_) {}
        if (position == null) {
          return {'status': 'error', 'address': 'Location Error: $e'};
        }
      }

      // On Web, reverse geocoding is unimplemented. Return coordinates directly.
      if (kIsWeb) {
        return {
          'status': 'success',
          'latitude': position.latitude.toStringAsFixed(4),
          'longitude': position.longitude.toStringAsFixed(4),
          'address': 'Web GPS: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}',
        };
      }

      // Try reverse geocoding to get human-readable address on mobile (Android/iOS)
      try {
        final List<geo.Placemark> placemarks = await geo.Geocoding().placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );

        if (placemarks.isNotEmpty) {
          final geo.Placemark place = placemarks.first;
          final String address = _formatAddress(place, '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}');
          
          return {
            'status': 'success',
            'latitude': position.latitude.toStringAsFixed(4),
            'longitude': position.longitude.toStringAsFixed(4),
            'address': address,
          };
        }
      } catch (_) {}

      // Fallback to coordinates
      return {
        'status': 'success',
        'latitude': position.latitude.toStringAsFixed(4),
        'longitude': position.longitude.toStringAsFixed(4),
        'address': '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}',
      };
    } catch (e) {
      return {'status': 'error', 'address': 'Location Error: $e'};
    }
  }

  /// Geocodes a city name to its coordinates and resolved name.
  static Future<Map<String, String>> getLocationFromCity(String cityName) async {
    try {
      if (kIsWeb) {
        // Geocoding package is not supported on web. Return fallback mock success.
        return {
          'status': 'success',
          'address': cityName,
          'latitude': '0.0',
          'longitude': '0.0',
        };
      }

      // Try geocoding the full name entered by the user
      List<geo.Location> locations = [];
      try {
        locations = await geo.Geocoding().locationFromAddress(cityName);
      } catch (_) {}

      final parts = cityName.split(',');
      final String? typedArea = parts.length >= 2 ? parts[0].trim() : null;
      final String typedCity = parts.length >= 2 ? parts[1].trim() : cityName.trim();

      if (locations.isNotEmpty) {
        final geo.Location loc = locations.first;
        try {
          final List<geo.Placemark> placemarks = await geo.Geocoding().placemarkFromCoordinates(
            loc.latitude,
            loc.longitude,
          );
          if (placemarks.isNotEmpty) {
            final geo.Placemark place = placemarks.first;
            final String resolvedCity = place.locality ?? place.subAdministrativeArea ?? place.administrativeArea ?? '';
            
            // Check if the geocoder resolved to the correct city/district (case insensitive check)
            if (typedCity.isEmpty || 
                resolvedCity.toLowerCase().contains(typedCity.toLowerCase()) || 
                typedCity.toLowerCase().contains(resolvedCity.toLowerCase())) {
              final String address = _formatAddress(place, cityName);
              return {
                'status': 'success',
                'latitude': loc.latitude.toStringAsFixed(4),
                'longitude': loc.longitude.toStringAsFixed(4),
                'address': address,
              };
            }
          }
        } catch (_) {}
      }

      // Fallback: If the full search resolved to a different city or failed, geocode just the city name
      if (typedCity.isNotEmpty && typedCity.toLowerCase() != cityName.toLowerCase()) {
        try {
          final List<geo.Location> cityLocations = await geo.Geocoding().locationFromAddress(typedCity);
          if (cityLocations.isNotEmpty) {
            final geo.Location cityLoc = cityLocations.first;
            final List<geo.Placemark> cityPlacemarks = await geo.Geocoding().placemarkFromCoordinates(
              cityLoc.latitude,
              cityLoc.longitude,
            );
            if (cityPlacemarks.isNotEmpty) {
              final geo.Placemark place = cityPlacemarks.first;
              final String cityAddress = _formatAddress(place, typedCity);
              final String finalAddress = typedArea != null ? '$typedArea, $cityAddress' : cityAddress;

              return {
                'status': 'success',
                'latitude': cityLoc.latitude.toStringAsFixed(4),
                'longitude': cityLoc.longitude.toStringAsFixed(4),
                'address': finalAddress,
              };
            }
          }
        } catch (_) {}
      }

      // Last resort: Return search term with first matched coordinates
      if (locations.isNotEmpty) {
        final geo.Location loc = locations.first;
        return {
          'status': 'success',
          'latitude': loc.latitude.toStringAsFixed(4),
          'longitude': loc.longitude.toStringAsFixed(4),
          'address': cityName,
        };
      }

      return {'status': 'error', 'address': 'Location not found'};
    } catch (e) {
      return {'status': 'error', 'address': 'Could not resolve location: $e'};
    }
  }

  /// Reverse geocode coordinates to get the city name
  static Future<String> getCityFromCoordinates(double lat, double lng) async {
    if (kIsWeb) return 'Bengaluru';
    try {
      final List<geo.Placemark> placemarks = await geo.Geocoding().placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        final geo.Placemark place = placemarks.first;
        return place.locality ?? place.subAdministrativeArea ?? place.administrativeArea ?? 'Bengaluru';
      }
    } catch (_) {}
    return 'Bengaluru';
  }

  /// Helper to format Placemark into "Area, City" layout.
  static String _formatAddress(geo.Placemark place, String fallback) {
    final String locality = place.locality ?? '';

    if (locality.isNotEmpty) {
      return locality;
    }

    // Fallback: If locality is empty, try subAdministrativeArea or administrativeArea
    final String subAdmin = place.subAdministrativeArea ?? '';
    final String adminArea = place.administrativeArea ?? '';
    if (subAdmin.isNotEmpty) {
      return subAdmin;
    } else if (adminArea.isNotEmpty) {
      return adminArea;
    }

    return fallback;
  }
}
