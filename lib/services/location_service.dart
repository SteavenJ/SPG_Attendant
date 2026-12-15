import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

enum LocationIssueType {
  pending,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeoutOrFailed,
}

class LocationService {
  static const String fetchingPlaceholder = 'Fetching location...';
  static const String errServiceDisabled = 'Location services are disabled.';
  static const String errPermissionDenied = 'Location permissions are denied.';
  static const String errPermissionPermanentlyDenied =
      'Location permissions are permanently denied.';
  static const String errTimeout = 'Location request timed out.';
  static const String errUnavailable = 'Unable to retrieve location.';

  final http.Client httpClient;

  LocationService({http.Client? httpClient})
      : httpClient = httpClient ?? http.Client();

  static LocationIssueType? getIssueType(String? address) {
    final normalized = (address ?? '').trim().toLowerCase();
    if (normalized.isEmpty || normalized.startsWith('fetching location')) {
      return LocationIssueType.pending;
    }
    if (normalized.contains('services are disabled')) {
      return LocationIssueType.serviceDisabled;
    }
    if (normalized.contains('permanently denied')) {
      return LocationIssueType.permissionDeniedForever;
    }
    if (normalized.contains('permissions are denied') ||
        normalized.contains('permission denied')) {
      return LocationIssueType.permissionDenied;
    }
    if (normalized.contains('timed out') ||
        normalized.contains('unable to retrieve')) {
      return LocationIssueType.timeoutOrFailed;
    }
    return null;
  }

  static bool isLocationValid(String? address) {
    return getIssueType(address) == null;
  }

  Future<bool> openAppSettings() async {
    if (kIsWeb) return false;
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  Future<bool> openLocationSettings() async {
    if (kIsWeb) return false;
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  Future<String> getCurrentAddress() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return errServiceDisabled;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return errPermissionDenied;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return errPermissionPermanentlyDenied;
      }

      final positionResult = await _resolvePositionWithFallback();
      if (positionResult.position == null) {
        return positionResult.timedOut ? errTimeout : errUnavailable;
      }

      final position = positionResult.position!;
      return await resolveAddressFromCoordinates(
        position.latitude,
        position.longitude,
      );
    } catch (_) {
      return errUnavailable;
    }
  }

  Future<({Position? position, bool timedOut})>
      _resolvePositionWithFallback() async {
    bool timedOut = false;

    // 1. Coba akurasi tinggi terlebih dahulu (10 detik)
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      return (position: pos, timedOut: false);
    } catch (e) {
      if (e.toString().toLowerCase().contains('timeout')) {
        timedOut = true;
      }
    }

    // 2. Fallback ke akurasi medium (lebih cepat di dalam gedung/mall via Wi-Fi & seluler)
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return (position: pos, timedOut: false);
    } catch (e) {
      if (e.toString().toLowerCase().contains('timeout')) {
        timedOut = true;
      }
    }

    // 3. Fallback posisi terakhir tersimpan (khusus Android/iOS, tidak didukung di Web)
    if (!kIsWeb) {
      try {
        final lastPos = await Geolocator.getLastKnownPosition();
        if (lastPos != null) {
          return (position: lastPos, timedOut: false);
        }
      } catch (_) {}
    }

    return (position: null, timedOut: timedOut);
  }

  Future<String> resolveAddressFromCoordinates(double lat, double lng) async {
    final coordLabel =
        'Lat: ${lat.toStringAsFixed(4)}, Lng: ${lng.toStringAsFixed(4)}';

    // 1. Native Geocoding (Android/iOS)
    if (!kIsWeb) {
      try {
        final placemarks = await placemarkFromCoordinates(lat, lng);
        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          final parts = _uniqueNonEmpty([
            place.street,
            place.locality,
            place.country,
          ]);
          if (parts.isNotEmpty) {
            return '${parts.join(', ')} ($coordLabel)';
          }
        }
      } catch (_) {}
    }

    // 2. Fallback Reverse Geocoding via OpenStreetMap Nominatim (bekerja di Web & Mobile)
    final nominatimAddress = await _reverseGeocodeNominatim(lat, lng);
    if (nominatimAddress != null && nominatimAddress.isNotEmpty) {
      return '$nominatimAddress ($coordLabel)';
    }

    // 3. Fallback cadangan via BigDataCloud client-side reverse geocode
    final bdcAddress = await _reverseGeocodeBigDataCloud(lat, lng);
    if (bdcAddress != null && bdcAddress.isNotEmpty) {
      return '$bdcAddress ($coordLabel)';
    }

    return 'Lat: ${lat.toStringAsFixed(6)}, Lng: ${lng.toStringAsFixed(6)}';
  }

  Future<String?> _reverseGeocodeNominatim(double lat, double lng) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': lat.toString(),
        'lon': lng.toString(),
        'accept-language': 'id',
      });
      final headers = <String, String>{
        'Accept': 'application/json',
        if (!kIsWeb) 'User-Agent': 'spg_attendant/1.0',
      };
      final resp = await httpClient
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          final addr = decoded['address'];
          if (addr is Map) {
            final primaryPlace = addr['mall'] ??
                addr['shop'] ??
                addr['amenity'] ??
                addr['building'] ??
                addr['road'];
            final area = addr['suburb'] ??
                addr['city_district'] ??
                addr['village'] ??
                addr['neighbourhood'];
            final city = addr['city'] ?? addr['town'] ?? addr['county'];
            final country = addr['country'];
            final parts = _uniqueNonEmpty([
              primaryPlace?.toString(),
              area?.toString(),
              city?.toString(),
              country?.toString(),
            ]);
            if (parts.isNotEmpty) {
              return parts.join(', ');
            }
          }
          final display = decoded['display_name']?.toString().trim() ?? '';
          if (display.isNotEmpty) {
            final shortParts = display
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .take(4)
                .toList();
            if (shortParts.isNotEmpty) {
              return shortParts.join(', ');
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _reverseGeocodeBigDataCloud(double lat, double lng) async {
    try {
      final uri = Uri.https(
        'api.bigdatacloud.net',
        '/data/reverse-geocode-client',
        {
          'latitude': lat.toString(),
          'longitude': lng.toString(),
          'localityLanguage': 'id',
        },
      );
      final resp = await httpClient
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          final parts = _uniqueNonEmpty([
            decoded['locality']?.toString(),
            decoded['city']?.toString(),
            decoded['countryName']?.toString(),
          ]);
          if (parts.isNotEmpty) {
            return parts.join(', ');
          }
        }
      }
    } catch (_) {}
    return null;
  }

  List<String> _uniqueNonEmpty(List<String?> items) {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in items) {
      final val = raw?.trim() ?? '';
      if (val.isEmpty) continue;
      final lower = val.toLowerCase();
      if (lower == 'unnamed road' || seen.contains(lower)) continue;
      seen.add(lower);
      result.add(val);
    }
    return result;
  }
}
