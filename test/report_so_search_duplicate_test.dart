import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spg_attendant/screens/report_screen.dart';
import 'package:spg_attendant/services/api_service.dart';
import 'package:spg_attendant/services/storage_service.dart';

class MockApiService extends Mock implements ApiService {}

class MockStorageService extends Mock implements StorageService {}

void main() {
  test('extractSoTokens splits multiple SOs and ignores placeholders', () {
    expect(ReportScreen.extractSoTokens('SO-101, SO-102; 0 ; -'), ['SO-101', 'SO-102']);
    expect(ReportScreen.extractSoTokens('124'), ['124']);
    expect(ReportScreen.extractSoTokens(''), isEmpty);
  });

  test('findDuplicateSoNumbers detects matching SO numbers case-insensitively', () {
    final history = [
      {
        'lawNoSo': 'SO-101, SO-102',
        'sbNoSo': '',
        'sofaNoSo': '124',
        'bedNoSo': '',
      },
    ];

    final dups = ReportScreen.findDuplicateSoNumbers(
      history,
      lawNoSo: 'so-102',
      sbNoSo: 'SB-99',
      sofaNoSo: '124',
      bedNoSo: '',
    );
    expect(dups, ['so-102', '124']);

    final noDups = ReportScreen.findDuplicateSoNumbers(
      history,
      lawNoSo: 'SO-999',
      sbNoSo: '',
      sofaNoSo: '125',
      bedNoSo: '',
    );
    expect(noDups, isEmpty);
  });

  test('matchesSearchQuery matches No. SO, SPG name, store, or value', () {
    final item = {
      'nama': 'SURI SARTIKA SARI',
      'toko': 'CBS',
      'tanggal': '2026-12-14',
      'lawNoSo': 'SO-101',
      'sbNoSo': '',
      'sofaNoSo': '124',
      'bedNoSo': '',
      'total': 4160000,
    };

    expect(ReportScreen.matchesSearchQuery(item, '124'), isTrue);
    expect(ReportScreen.matchesSearchQuery(item, 'so-101'), isTrue);
    expect(ReportScreen.matchesSearchQuery(item, 'suri'), isTrue);
    expect(ReportScreen.matchesSearchQuery(item, '4160000'), isTrue);
    expect(ReportScreen.matchesSearchQuery(item, 'SO-999'), isFalse);
  });

  testWidgets('Data Penjualan search bar filters transactions by No. SO',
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
    when(() => mockApiService.fetchPencapaian(
          any(),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => null);
    when(() => mockApiService.fetchSalesHistory(
          employeeId: any(named: 'employeeId'),
          toko: any(named: 'toko'),
          tanggal: any(named: 'tanggal'),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {
          'status': 'success',
          'periods': ['2026-12'],
          'stores': ['CBS'],
          'data': [
            {
              'tanggal': '2026-12-14',
              'periode': '2026-12',
              'id': '16',
              'nama': 'SURI SARTIKA SARI',
              'toko': 'CBS',
              'sofaQty': 1,
              'sofaValue': 4160000,
              'sofaNoSo': '124',
              'total': 4160000,
            },
            {
              'tanggal': '2026-12-13',
              'periode': '2026-12',
              'id': '16',
              'nama': 'SURI SARTIKA SARI',
              'toko': 'CBS',
              'lawQtyOs': 1,
              'lawValue': 3600000,
              'lawNoSo': '999',
              'total': 3600000,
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

    await tester.tap(find.text('Data Penjualan'));
    await tester.pumpAndSettle();

    expect(find.text('2 Transaksi'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('sales_search_field')), '124');
    await tester.pumpAndSettle();

    expect(find.text('1 Transaksi'), findsOneWidget);
    expect(find.text('Rp 4.160.000'), findsWidgets);
  });

  testWidgets('submitting duplicate No. SO shows warning dialog before sending',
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
    when(() => mockApiService.fetchPencapaian(
          any(),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {
          'status': 'success',
          'isAdmin': false,
          'periode': '2026-12',
          'personal': {'id': '16', 'name': 'SURI', 'toko': 'CBS', 'target': 85000000, 'actual': 4160000, 'percentage': 4.9, 'shortage': 95.1},
          'podium': [],
          'leaderboard': [],
        });
    when(() => mockApiService.fetchSalesHistory(
          employeeId: any(named: 'employeeId'),
          toko: any(named: 'toko'),
          tanggal: any(named: 'tanggal'),
          periode: any(named: 'periode'),
        )).thenAnswer((_) async => {
          'status': 'success',
          'periods': ['2026-12'],
          'stores': ['CBS'],
          'data': [
            {
              'tanggal': '2026-12-14',
              'periode': '2026-12',
              'id': '16',
              'nama': 'SURI SARTIKA SARI',
              'toko': 'CBS',
              'sofaQty': 1,
              'sofaValue': 4160000,
              'sofaNoSo': '124',
              'total': 4160000,
            },
          ],
        });
    when(() => mockApiService.submitSalesReport(any())).thenAnswer((_) async => true);

    await tester.pumpWidget(
      MaterialApp(
        home: ReportScreen(
          apiService: mockApiService,
          storageService: mockStorageService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter duplicate SO '124' and value in Sofa card
    final soFields = find.widgetWithText(TextFormField, 'Nomor SO');
    expect(soFields, findsNWidgets(4));

    await tester.ensureVisible(soFields.at(2)); // Sofa Nomor SO
    await tester.pumpAndSettle();
    await tester.enterText(soFields.at(2), '124');
    await tester.enterText(find.widgetWithText(TextFormField, 'QTY').first, '1');
    await tester.pumpAndSettle();

    final submitBtn = find.text('Kirim Laporan Penjualan');
    await tester.ensureVisible(submitBtn);
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    // Should prompt duplicate SO warning and NOT submit yet
    expect(find.textContaining('Nomor SO Sudah Pernah Dicatat'), findsOneWidget);
    verifyNever(() => mockApiService.submitSalesReport(any()));

    // Confirm "Tetap Kirim"
    await tester.tap(find.text('Tetap Kirim'));
    await tester.pumpAndSettle();
    verify(() => mockApiService.submitSalesReport(any())).called(1);
  });
}
