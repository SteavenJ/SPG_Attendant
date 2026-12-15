import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spg_attendant/screens/report_screen.dart';
import 'package:spg_attendant/services/api_service.dart';
import 'package:spg_attendant/services/storage_service.dart';

class MockApiService extends Mock implements ApiService {}

class MockStorageService extends Mock implements StorageService {}

void main() {
  test('computeDailyRunRate computes remaining days and daily needed revenue accurately', () {
    // Dec 15 in 31-day month => 17 days remaining (Dec 15..31)
    final result = ReportScreen.computeDailyRunRate(
      neededAmount: 17000000,
      target100Amount: 85000000,
      actualAmount: 24960000,
      referenceDate: DateTime(2026, 12, 15),
    );

    expect(result['remainingDays'], 17);
    expect(result['dailyForNextTier'], 1000000); // 17,000,000 / 17
    expect(result['shortageTo100'], 60040000);   // 85,000,000 - 24,960,000
    expect(result['dailyFor100'], 3531765);      // ceil(60,040,000 / 17)
  });

  test('computeDailyRunRate clamps remaining days and zero shortage when target exceeded', () {
    final result = ReportScreen.computeDailyRunRate(
      neededAmount: 0,
      target100Amount: 50000000,
      actualAmount: 65000000,
      referenceDate: DateTime(2026, 12, 31),
    );

    expect(result['remainingDays'], 1);
    expect(result['dailyForNextTier'], 0);
    expect(result['shortageTo100'], 0);
    expect(result['dailyFor100'], 0);
  });

  testWidgets('Pencapaian Toko highlights user store in leaderboard and shows daily run-rate',
      (WidgetTester tester) async {
    final mockApiService = MockApiService();
    final mockStorageService = MockStorageService();

    when(() => mockStorageService.getSavedEmployeeId())
        .thenAnswer((_) async => '16');
    when(() => mockStorageService.setSavedEmployeeId(any()))
        .thenAnswer((_) async {});
    when(() => mockApiService.fetchPromotorNames(
          forceRefresh: any(named: 'forceRefresh'),
        )).thenAnswer((_) async => {'16': 'SURI SARTIKA SARI'});
    when(() => mockApiService.fetchSalesHistory(
          employeeId: any(named: 'employeeId'),
          toko: any(named: 'toko'),
          tanggal: any(named: 'tanggal'),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {
          'status': 'success',
          'periods': ['2026-12'],
          'stores': ['CBS'],
          'data': [],
        });
    when(() => mockApiService.fetchPencapaian(
          any(),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {
          'status': 'success',
          'isAdmin': false,
          'periode': '2026-12',
          'personal': {
            'id': '16',
            'name': 'SURI SARTIKA SARI',
            'toko': 'CBS',
            'rank': 4,
            'target': 85000000,
            'actual': 24960000,
            'percentage': 29.4,
            'shortage': 70.6,
          },
          'qtySummary': {'lawOs': 2, 'lawNh': 0, 'superbed': 2, 'sofa': 1, 'bedding': 1, 'total': 6},
          'podium': [
            {'rank': 1, 'toko': 'CENTRO'},
            {'rank': 2, 'toko': 'RUMAH PERABOT'},
            {'rank': 3, 'toko': 'GRAND TOSERBA'},
          ],
          'leaderboard': [
            {'rank': 4, 'toko': 'CBS'},
            {'rank': 5, 'toko': 'LAVITA'},
          ],
        });

    await tester.pumpWidget(
      MaterialApp(
        home: ReportScreen(
          apiService: mockApiService,
          storageService: mockStorageService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open drawer and navigate to Pencapaian Toko
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pencapaian Toko').first);
    await tester.pumpAndSettle();

    // Own store badge in leaderboard
    expect(find.text('Toko Anda'), findsOneWidget);

    // Daily run-rate text inside incentive progress card
    expect(find.textContaining('/hari'), findsWidgets);
  });
}
