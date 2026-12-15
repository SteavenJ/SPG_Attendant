import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spg_attendant/screens/attendance_screen.dart';
import 'package:spg_attendant/services/api_service.dart';
import 'package:spg_attendant/services/location_service.dart';
import 'package:spg_attendant/services/storage_service.dart';

class MockApiService extends Mock implements ApiService {}

class MockLocationService extends Mock implements LocationService {}

class MockStorageService extends Mock implements StorageService {}

void main() {
  test('summarizeTeamAttendanceToday classifies active, completed, and absent SPGs', () {
    final now = DateTime(2026, 12, 15, 11, 0);
    final promotors = <String, String>{
      '16': 'SURI SARTIKA SARI',
      '23': 'DEWI LESTARI',
      '14': 'ANDI PRATAMA',
      '101': 'ADMINISTRATOR',
    };

    final rawEvents = [
      // ID 16 clocked in today -> active
      {
        'employeeId': '16',
        'type': 'Clock In',
        'timestamp': '2026-12-15 8:16:27',
        'address': 'Lat: -5.12, Lng: 119.41',
      },
      // ID 23 clocked in & out today -> completed
      {
        'employeeId': '23',
        'type': 'Clock In',
        'timestamp': '2026-12-15 08:00:00',
        'address': 'Mall Palopo',
      },
      {
        'employeeId': '23',
        'type': 'Clock Out',
        'timestamp': '2026-12-15 10:45:00',
        'address': 'Mall Palopo',
      },
      // ID 14 only clocked in yesterday -> absent today
      {
        'employeeId': '14',
        'type': 'Clock In',
        'timestamp': '2026-12-14 09:00:00',
        'address': 'CBS',
      },
    ];

    final overview = StorageService.summarizeTeamAttendanceToday(
      rawEvents,
      promotors,
      now: now,
    );

    expect(overview.totalMembers, 3); // excludes 101
    expect(overview.activeCount, 1);
    expect(overview.completedCount, 1);
    expect(overview.absentCount, 1);

    final suri = overview.items.firstWhere((e) => e.employeeId == '16');
    expect(suri.status, TeamMemberAttendanceStatus.active);
    expect(suri.clockInTime, '08:16');
    expect(suri.clockOutTime, isNull);

    final dewi = overview.items.firstWhere((e) => e.employeeId == '23');
    expect(dewi.status, TeamMemberAttendanceStatus.completed);
    expect(dewi.clockInTime, '08:00');
    expect(dewi.clockOutTime, '10:45');

    final andi = overview.items.firstWhere((e) => e.employeeId == '14');
    expect(andi.status, TeamMemberAttendanceStatus.absent);
    expect(andi.clockInTime, isNull);
  });

  testWidgets('Entering ID 101 in AttendanceScreen prompts PIN 3838 and opens Monitoring Absensi Tim',
      (WidgetTester tester) async {
    final mockApi = MockApiService();
    final mockLocation = MockLocationService();
    final mockStorage = MockStorageService();

    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final currPeriod = DateFormat('yyyy-MM').format(DateTime.now());

    when(() => mockStorage.getSavedEmployeeId()).thenAnswer((_) async => null);
    when(() => mockStorage.setSavedEmployeeId(any())).thenAnswer((_) async {});
    when(() => mockStorage.getTodayAttendanceStatus(any()))
        .thenAnswer((_) async => TodayAttendanceStatus.empty());
    when(() => mockStorage.getWeeklyAttendanceSummary(any()))
        .thenAnswer((_) async => WeeklyAttendanceSummary.empty());
    when(() => mockStorage.getMonthlyAttendanceSummary(
          any(),
          targetMonth: any(named: 'targetMonth'),
        )).thenAnswer((_) async => MonthlyAttendanceSummary.empty());
    when(() => mockStorage.mergeExternalAttendanceEvents(any()))
        .thenAnswer((_) async {});

    when(() => mockLocation.getCurrentAddress())
        .thenAnswer((_) async => 'Lat: -5.1285, Lng: 119.4187');

    when(() => mockApi.fetchPromotorNames(forceRefresh: any(named: 'forceRefresh')))
        .thenAnswer((_) async => {
              '16': 'SURI SARTIKA SARI',
              '23': 'DEWI LESTARI',
            });
    when(() => mockApi.fetchAttendanceHistory(
          employeeId: any(named: 'employeeId'),
          periode: any(named: 'periode'),
        )).thenAnswer((invocation) async {
      final empId = invocation.namedArguments[#employeeId] as String?;
      if (empId == '101') {
        return {
          'status': 'success',
          'data': [
            {
              'employeeId': '16',
              'type': 'Clock In',
              'timestamp': '$todayStr 08:16:00',
              'address': 'Mall Makassar',
            },
          ],
        };
      }
      return {'status': 'success', 'data': []};
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AttendanceScreen(
          apiService: mockApi,
          locationService: mockLocation,
          storageService: mockStorage,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Type ID 101 into Employee ID field
    final idField = find.byType(TextField).first;
    await tester.enterText(idField, '101');
    await tester.pumpAndSettle();

    // Admin PIN dialog must appear
    expect(find.text('Verifikasi Akses Admin'), findsOneWidget);

    // Try wrong PIN -> shows error
    final pinField = find.byType(TextField).last;
    await tester.enterText(pinField, '1234');
    await tester.pumpAndSettle();
    expect(find.text('PIN Admin salah! Silakan coba lagi.'), findsOneWidget);

    // Enter correct PIN 3838
    await tester.enterText(pinField, '3838');
    await tester.pumpAndSettle();

    // Admin Monitoring Card should be displayed with team stats
    verify(() => mockApi.fetchAttendanceHistory(
          employeeId: '101',
          periode: currPeriod,
        )).called(greaterThanOrEqualTo(1));

    expect(find.text('Monitoring Absensi Tim'), findsOneWidget);
    expect(find.text('SURI SARTIKA SARI'), findsOneWidget);
    expect(find.text('DEWI LESTARI'), findsOneWidget);

    // Filter to Belum Absen -> SURI disappears, DEWI stays
    final absentChip = find.text('Belum Absen (1)');
    await tester.ensureVisible(absentChip);
    await tester.pumpAndSettle();
    await tester.tap(absentChip);
    await tester.pumpAndSettle();
    expect(find.text('SURI SARTIKA SARI'), findsNothing);
    expect(find.text('DEWI LESTARI'), findsOneWidget);
  });
}
