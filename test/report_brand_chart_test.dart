import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spg_attendant/screens/report_screen.dart';
import 'package:spg_attendant/services/api_service.dart';
import 'package:spg_attendant/services/storage_service.dart';

class MockApiService extends Mock implements ApiService {}

class MockStorageService extends Mock implements StorageService {}

void main() {
  test('computeBrandRevenueBreakdown filters by empId and targetMonth and computes percentages', () {
    final now = DateTime.now();
    final targetMonth = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    final salesList = [
      {
        'id': '16',
        'periode': targetMonth,
        'lawValue': 6000000,
        'sbValue': 0,
        'sofaValue': 4000000,
        'bedValue': 0,
      },
      {
        // Different month -> ignored
        'id': '16',
        'periode': '2020-01',
        'lawValue': 9999999,
      },
      {
        // Different SPG -> ignored when isAdmin == false
        'id': '23',
        'periode': targetMonth,
        'sbValue': 5000000,
      },
    ];

    final res = ReportScreen.computeBrandRevenueBreakdown(
      salesList,
      targetMonth: targetMonth,
      empId: '16',
      isAdmin: false,
    );

    expect(res['total'], 10000000);
    final amounts = res['amounts'] as Map<String, int>;
    expect(amounts['lawrence'], 6000000);
    expect(amounts['sofa'], 4000000);
    expect(amounts['superbed'], 0);
    expect(amounts['bedding'], 0);

    final slices = res['slices'] as List<Map<String, dynamic>>;
    expect(slices.length, 2);
    expect(slices[0]['name'], 'Lawrence');
    expect((slices[0]['percentage'] as double), closeTo(60.0, 0.01));
    expect(slices[1]['name'], 'Sofa');
    expect((slices[1]['percentage'] as double), closeTo(40.0, 0.01));
  });

  test('computeBrandRevenueBreakdown aggregates all SPGs for admin and handles empty data', () {
    final salesList = [
      {'id': '16', 'tanggal': '2026-12-10', 'lawValue': 3000000, 'bedValue': 1000000},
      {'id': '23', 'tanggal': '2026-12-11', 'sbValue': 4000000, 'sofaValue': 2000000},
    ];

    final adminRes = ReportScreen.computeBrandRevenueBreakdown(
      salesList,
      targetMonth: '2026-12',
      empId: '101',
      isAdmin: true,
    );
    expect(adminRes['total'], 10000000);
    expect((adminRes['slices'] as List).length, 4);

    final emptyRes = ReportScreen.computeBrandRevenueBreakdown(
      const [],
      targetMonth: '2026-12',
      empId: '16',
      isAdmin: false,
    );
    expect(emptyRes['total'], 0);
    expect((emptyRes['slices'] as List), isEmpty);
  });

  testWidgets('Pencapaian Toko displays Komposisi Omset Brand PieChart', (WidgetTester tester) async {
    final mockApiService = MockApiService();
    final mockStorageService = MockStorageService();
    final now = DateTime.now();
    final currPeriod = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    when(() => mockStorageService.getSavedEmployeeId()).thenAnswer((_) async => '16');
    when(() => mockStorageService.setSavedEmployeeId(any())).thenAnswer((_) async {});
    when(() => mockApiService.fetchPromotorNames(forceRefresh: any(named: 'forceRefresh')))
        .thenAnswer((_) async => {'16': 'SURI SARTIKA SARI'});
    when(() => mockApiService.fetchPencapaian(
          any(),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {
          'status': 'success',
          'isAdmin': false,
          'periode': currPeriod,
          'personal': {
            'id': '16',
            'name': 'SURI SARTIKA SARI',
            'toko': 'CBS',
            'rank': 1,
            'target': 100000000,
            'actual': 50000000,
            'percentage': 50.0,
            'shortage': 50.0,
          },
          'podium': [
            {'rank': 1, 'toko': 'CBS'},
          ],
          'leaderboard': [
            {
              'rank': 1,
              'toko': 'CBS',
              'target': 100000000,
              'actual': 50000000,
              'percentage': 50.0,
            },
          ],
        });
    when(() => mockApiService.fetchSalesHistory(
          employeeId: any(named: 'employeeId'),
          toko: any(named: 'toko'),
          tanggal: any(named: 'tanggal'),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {
          'status': 'success',
          'periods': [currPeriod],
          'stores': ['CBS'],
          'data': [
            {
              'tanggal': '$currPeriod-10',
              'periode': currPeriod,
              'id': '16',
              'nama': 'SURI SARTIKA SARI',
              'toko': 'CBS',
              'lawQtyOs': 1,
              'lawValue': 6000000,
              'sofaQty': 1,
              'sofaValue': 4000000,
              'total': 10000000,
            },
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

    final chartTitle = find.text('KOMPOSISI OMSET BRAND');
    await tester.scrollUntilVisible(
      chartTitle,
      300.0,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(chartTitle, findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);
    expect(find.textContaining('60.0%'), findsOneWidget);
    expect(find.textContaining('40.0%'), findsOneWidget);
  });
}
