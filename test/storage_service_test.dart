import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spg_attendant/services/storage_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Calculates weekly hours correctly and gets clock state', () async {
    final storageService = StorageService();
    
    // Initial state
    expect(await storageService.getClockStateToday('EMP1'), 'Clock In');

    // Simulate events from this week
    DateTime today = DateTime.now();
    DateTime clockIn = DateTime(today.year, today.month, today.day, 8, 0, 0);
    DateTime clockOut = DateTime(today.year, today.month, today.day, 16, 30, 0); // 8.5 hours
    
    await storageService.saveEvent(clockIn.toString(), 'EMP1', 'Clock In');
    expect(await storageService.getClockStateToday('EMP1'), 'Clock Out');

    await storageService.saveEvent(clockOut.toString(), 'EMP1', 'Clock Out');
    expect(await storageService.getClockStateToday('EMP1'), 'Clock In');
    
    final weeklyHours = await storageService.getWeeklyHours('EMP1');
    expect(weeklyHours[today.weekday], 8.5);

    // Another employee has empty hours and 'Clock In' state
    expect(await storageService.getClockStateToday('EMP2'), 'Clock In');
    final weeklyHoursEmp2 = await storageService.getWeeklyHours('EMP2');
    expect(weeklyHoursEmp2[today.weekday], 0);
  });

  test('setSavedEmployeeId never stores ID 101 to prevent persistent admin access', () async {
    final storageService = StorageService();

    // Normal SPG ID should be saved
    await storageService.setSavedEmployeeId('17');
    expect(await storageService.getSavedEmployeeId(), '17');

    // ID 101 (Admin) must be removed / rejected from storage
    await storageService.setSavedEmployeeId('101');
    expect(await storageService.getSavedEmployeeId(), isNull);

    // Whitespace ' 101 ' also rejected
    await storageService.setSavedEmployeeId('17');
    expect(await storageService.getSavedEmployeeId(), '17');
    await storageService.setSavedEmployeeId(' 101 ');
    expect(await storageService.getSavedEmployeeId(), isNull);
  });

  test('parseTimestamp and mergeExternalAttendanceEvents handle 1-digit hours and GMT formats', () async {
    final storageService = StorageService();
    final parsedSingleHour = StorageService.parseTimestamp('2026-12-15 8:16:27');
    expect(parsedSingleHour, DateTime(2026, 12, 15, 8, 16, 27));

    final parsedGmt = StorageService.parseTimestamp('Wed Nov 18 2026 11:04:30 GMT+0800 (Waktu Indonesia Tengah)');
    expect(parsedGmt, DateTime(2026, 11, 18, 11, 4, 30));

    await storageService.mergeExternalAttendanceEvents([
      {
        'timestamp': '2026-12-14 8:21:56',
        'employeeId': '16',
        'type': 'Clock In',
        'address': 'Lat: -5.12, Lng: 119.41',
      },
      {
        'timestamp': '2026-12-14 17:27:00',
        'employeeId': '16',
        'type': 'Clock Out',
        'address': 'Lat: -5.12, Lng: 119.41',
      },
    ]);

    final monthly = await storageService.getMonthlyAttendanceSummary('16', targetMonth: '2026-12');
    final dec14 = monthly.dailyLogs.firstWhere((l) => l.date.day == 14);
    expect(dec14.clockInTime, '2026-12-14 08:21:56');
    expect(dec14.clockOutTime, '2026-12-14 17:27:00');
    expect(dec14.hours, closeTo(9.1, 0.05));
  });
}
