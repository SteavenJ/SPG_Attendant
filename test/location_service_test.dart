import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spg_attendant/services/location_service.dart';

void main() {
  group('LocationService Validation & Reverse Geocoding', () {
    test('identifies invalid and pending location states accurately', () {
      expect(LocationService.isLocationValid(LocationService.fetchingPlaceholder), isFalse);
      expect(LocationService.isLocationValid(LocationService.errServiceDisabled), isFalse);
      expect(LocationService.isLocationValid(LocationService.errPermissionDenied), isFalse);
      expect(LocationService.isLocationValid(LocationService.errPermissionPermanentlyDenied), isFalse);
      expect(LocationService.isLocationValid(LocationService.errTimeout), isFalse);
      expect(LocationService.isLocationValid(LocationService.errUnavailable), isFalse);
      expect(LocationService.isLocationValid(''), isFalse);
      expect(LocationService.isLocationValid(null), isFalse);

      expect(LocationService.getIssueType('Fetching location...'), LocationIssueType.pending);
      expect(
        LocationService.getIssueType('Location permissions are permanently denied.'),
        LocationIssueType.permissionDeniedForever,
      );
      expect(
        LocationService.getIssueType('Location services are disabled.'),
        LocationIssueType.serviceDisabled,
      );
    });

    test('identifies resolved addresses and coordinate-only strings as valid', () {
      expect(
        LocationService.isLocationValid('Trans Studio Mall Makassar, Tamalate, Indonesia (Lat: -5.1614, Lng: 119.3941)'),
        isTrue,
      );
      expect(
        LocationService.isLocationValid('Lat: -5.128545, Lng: 119.418778'),
        isTrue,
      );
    });

    test('resolves address via Nominatim HTTP fallback when native geocoding is unavailable', () async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          return http.Response(
            jsonEncode({
              'address': {
                'mall': 'Trans Studio Mall Makassar',
                'suburb': 'Tamalate',
                'city': 'Makassar',
                'country': 'Indonesia',
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final service = LocationService(httpClient: mockClient);
      final resolved = await service.resolveAddressFromCoordinates(-5.1614, 119.3941);

      expect(
        resolved,
        'Trans Studio Mall Makassar, Tamalate, Makassar, Indonesia (Lat: -5.1614, Lng: 119.3941)',
      );
    });

    test('falls back to BigDataCloud and then Lat/Lng when Nominatim fails', () async {
      final bdcClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          return http.Response('rate limited', 429);
        }
        if (request.url.host == 'api.bigdatacloud.net') {
          return http.Response(
            jsonEncode({
              'locality': 'Bontoala',
              'city': 'Kota Makassar',
              'countryName': 'Indonesia',
            }),
            200,
          );
        }
        return http.Response('error', 500);
      });

      final serviceWithBdc = LocationService(httpClient: bdcClient);
      final resolvedBdc = await serviceWithBdc.resolveAddressFromCoordinates(-5.128545, 119.418778);
      expect(resolvedBdc, 'Bontoala, Kota Makassar, Indonesia (Lat: -5.1285, Lng: 119.4188)');

      final failingClient = MockClient((_) async => http.Response('offline', 503));
      final offlineService = LocationService(httpClient: failingClient);
      final resolvedOffline = await offlineService.resolveAddressFromCoordinates(-5.128545, 119.418778);
      expect(resolvedOffline, 'Lat: -5.128545, Lng: 119.418778');
    });
  });
}
