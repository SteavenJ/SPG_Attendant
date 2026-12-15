import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spg_attendant/screens/attendance_screen.dart';
import 'package:spg_attendant/services/api_service.dart';
import 'package:spg_attendant/services/location_service.dart';
import 'package:spg_attendant/services/storage_service.dart';

class MockApiService extends Mock implements ApiService {}
class MockLocationService extends Mock implements LocationService {}
class MockStorageService extends Mock implements StorageService {}

void main() {
  late MockApiService mockApiService;
  late MockLocationService mockLocationService;
  late MockStorageService mockStorageService;

  setUp(() {
    mockApiService = MockApiService();
    mockLocationService = MockLocationService();
    mockStorageService = MockStorageService();
    
    when(() => mockLocationService.getCurrentAddress())
        .thenAnswer((_) async => '123 Fake St (Lat: 0.0, Lng: 0.0)');
    
    when(() => mockApiService.fetchPromotorNames(forceRefresh: any(named: 'forceRefresh')))
        .thenAnswer((_) async => {'123': 'Test Employee'});

    when(() => mockApiService.fetchAttendanceHistory(
          employeeId: any(named: 'employeeId'),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {'status': 'success', 'data': []});

    when(() => mockStorageService.getSavedEmployeeId())
        .thenAnswer((_) async => null);

    when(() => mockStorageService.setSavedEmployeeId(any()))
        .thenAnswer((_) async {});

    when(() => mockStorageService.getTodayAttendanceStatus(any()))
        .thenAnswer((_) async => TodayAttendanceStatus.empty());

    when(() => mockStorageService.getWeeklyAttendanceSummary(any()))
        .thenAnswer((_) async => WeeklyAttendanceSummary.empty());

    when(() => mockStorageService.getMonthlyAttendanceSummary(any(), targetMonth: any(named: 'targetMonth')))
        .thenAnswer((_) async => MonthlyAttendanceSummary.empty());

    when(() => mockStorageService.mergeExternalAttendanceEvents(any()))
        .thenAnswer((_) async {});

    when(() => mockStorageService.getWeeklyHours(any()))
        .thenAnswer((_) async => {1: 8.0, 2: 8.0});

    when(() => mockStorageService.getClockStateToday(any()))
        .thenAnswer((_) async => 'Clock In');

    when(() => mockStorageService.saveEvent(
          any(),
          any(),
          any(),
          address: any(named: 'address'),
        )).thenAnswer((_) async {});
  });

  Widget createWidgetUnderTest() {
    return MaterialApp(
      home: AttendanceScreen(
        apiService: mockApiService,
        locationService: mockLocationService,
        storageService: mockStorageService,
      ),
    );
  }

  testWidgets('renders attendance screen with all components and graph', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('SPG Attendant'), findsOneWidget);
    expect(find.text('Weekly Summary'), findsOneWidget);
    expect(find.text('123 Fake St (Lat: 0.0, Lng: 0.0)'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    
    // Only Clock In should be visible initially
    expect(find.text('CLOCK IN'), findsOneWidget);
    expect(find.text('CLOCK OUT'), findsNothing);
  });

  testWidgets('pressing Clock In sends data to ApiService and saves to Storage', (WidgetTester tester) async {
    when(() => mockApiService.recordAttendance(
      timestamp: any(named: 'timestamp'),
      employeeId: any(named: 'employeeId'),
      type: any(named: 'type'),
      address: any(named: 'address'),
    )).thenAnswer((_) async => true);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '123');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('CLOCK IN'));
    await tester.pumpAndSettle();
    
    await tester.tap(find.text('CLOCK IN'), warnIfMissed: false);
    await tester.pump(); 
    await tester.pumpAndSettle(); 

    verify(() => mockApiService.recordAttendance(
      timestamp: any(named: 'timestamp'),
      employeeId: '123',
      type: 'Clock In',
      address: '123 Fake St (Lat: 0.0, Lng: 0.0)',
    )).called(1);
    
    verify(() => mockStorageService.saveEvent(
      any(),
      '123',
      'Clock In',
      address: any(named: 'address'),
    )).called(1);

    expect(find.text('Attendance recorded!'), findsOneWidget);
  });

  testWidgets('blocks Clock In and shows dialog when location permission is permanently denied', (WidgetTester tester) async {
    when(() => mockLocationService.getCurrentAddress())
        .thenAnswer((_) async => LocationService.errPermissionPermanentlyDenied);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '123');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('CLOCK IN'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('CLOCK IN'), warnIfMissed: false);
    await tester.pumpAndSettle();

    verifyNever(() => mockApiService.recordAttendance(
      timestamp: any(named: 'timestamp'),
      employeeId: any(named: 'employeeId'),
      type: any(named: 'type'),
      address: any(named: 'address'),
    ));
    expect(find.text('Location Permission Blocked'), findsOneWidget);
  });

  testWidgets('retries fetching location and blocks Clock In if location remains unavailable', (WidgetTester tester) async {
    when(() => mockLocationService.getCurrentAddress())
        .thenAnswer((_) async => LocationService.errTimeout);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '123');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('CLOCK IN'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('CLOCK IN'), warnIfMissed: false);
    await tester.pumpAndSettle();

    verify(() => mockLocationService.getCurrentAddress()).called(greaterThanOrEqualTo(2));
    verifyNever(() => mockApiService.recordAttendance(
      timestamp: any(named: 'timestamp'),
      employeeId: any(named: 'employeeId'),
      type: any(named: 'type'),
      address: any(named: 'address'),
    ));
    expect(find.text('Location Not Detected'), findsOneWidget);
  });

  test('filterMonthlyLogs excludes future dates and counts only elapsed absent days', () {
    final today = DateTime(2026, 12, 15);
    final logs = [
      DailyAttendanceLog(date: DateTime(2026, 12, 14), weekday: 1, hours: 9.1, clockInTime: '2026-12-14 08:21:56', status: 'Hadir (Selesai)'),
      DailyAttendanceLog(date: DateTime(2026, 12, 9), weekday: 3, hours: 0.0, status: 'Tidak Ada Absen'),
      DailyAttendanceLog(date: DateTime(2026, 12, 15), weekday: 2, hours: 1.7, clockInTime: '2026-12-15 08:16:27', status: 'Sedang Aktif', isOngoing: true),
      DailyAttendanceLog(date: DateTime(2026, 12, 16), weekday: 3, hours: 0.0, status: 'Mendatang'),
      DailyAttendanceLog(date: DateTime(2026, 12, 31), weekday: 4, hours: 0.0, status: 'Mendatang'),
    ];

    final allElapsed = AttendanceScreen.filterMonthlyLogs(
      logs,
      filterStatus: 'all',
      referenceToday: today,
    );
    expect(allElapsed.length, 3);
    expect(allElapsed.any((l) => l.date.day == 16 || l.date.day == 31), isFalse);

    final absentElapsed = AttendanceScreen.filterMonthlyLogs(
      logs,
      filterStatus: 'libur',
      referenceToday: today,
    );
    expect(absentElapsed.length, 1);
    expect(absentElapsed.first.date.day, 9);
  });

  test('formatDuration respects ENG and IND language modes', () {
    expect(
      AttendanceScreen.formatDuration(1 + 44 / 60.0, isIndo: false, isOngoing: true),
      '1h 44m (Active)',
    );
    expect(
      AttendanceScreen.formatDuration(1 + 44 / 60.0, isIndo: true, isOngoing: true),
      '1 Jam 44 Mnt (Aktif)',
    );
    expect(
      AttendanceScreen.formatDuration(0.5, isIndo: false, isOngoing: false),
      '30m',
    );
    expect(
      AttendanceScreen.formatDuration(0.5, isIndo: true, isOngoing: false),
      '30 Menit',
    );
  });

  testWidgets('Monthly View hides future dates and does not count them in Days Off / Absent',
      (WidgetTester tester) async {
    final now = DateTime.now();
    final todayZero = DateTime(now.year, now.month, now.day);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final logs = List.generate(daysInMonth, (i) {
      final d = DateTime(now.year, now.month, i + 1);
      final isFuture = d.isAfter(todayZero);
      final isToday = d.day == now.day;
      return DailyAttendanceLog(
        date: d,
        weekday: d.weekday,
        hours: isToday ? 2.0 : 0.0,
        clockInTime: isToday ? '2026-12-15 08:16:00' : null,
        status: isFuture ? 'Mendatang' : (isToday ? 'Sedang Aktif' : 'Tidak Ada Absen'),
        isOngoing: isToday,
      );
    });

    when(() => mockStorageService.getMonthlyAttendanceSummary(any(), targetMonth: any(named: 'targetMonth')))
        .thenAnswer((_) async => MonthlyAttendanceSummary(
              period: '${now.year}-${now.month.toString().padLeft(2, '0')}',
              year: now.year,
              month: now.month,
              totalDaysInMonth: daysInMonth,
              standardWorkingDays: 26,
              totalHours: 2.0,
              daysPresent: 1,
              avgHoursPerDay: 2.0,
              attendancePercentage: 3.8,
              dailyLogs: logs,
            ));

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Monthly View'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly View'));
    await tester.pumpAndSettle();

    expect(find.text('All Days (${now.day})'), findsOneWidget);
    expect(find.text('Attended Days (1)'), findsOneWidget);
    expect(find.text('Days Off / Absent (${now.day - 1})'), findsOneWidget);
  });
}
