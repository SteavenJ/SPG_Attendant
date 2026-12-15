import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spg_attendant/screens/report_screen.dart';
import 'package:spg_attendant/services/api_service.dart';
import 'package:spg_attendant/services/storage_service.dart';

class MockApiService extends Mock implements ApiService {}

class MockStorageService extends Mock implements StorageService {}

void main() {
  late MockApiService mockApiService;
  late MockStorageService mockStorageService;

  setUp(() {
    mockApiService = MockApiService();
    mockStorageService = MockStorageService();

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
              'timestamp': '2026-12-14 17:27:00',
              'tanggal': '2026-12-14',
              'periode': '2026-12',
              'id': '16',
              'nama': 'SURI SARTIKA SARI',
              'toko': 'CBS',
              'lawQtyOs': 0.5,
              'lawQtyNh': 0,
              'lawValue': 3000000,
              'lawNoSo': 'SO-101',
              'sbValue': 0,
              'sbNoSo': '',
              'sofaQty': 1,
              'sofaValue': 4160000,
              'sofaNoSo': '124',
              'bedValue': 0,
              'bedNoSo': '',
              'total': 7160000,
            },
          ],
        });
  });

  test('buildTransactionSummaryTags builds compact brand, qty, and SO summary', () {
    final tags = ReportScreen.buildTransactionSummaryTags({
      'lawQtyOs': 0.5,
      'lawQtyNh': 1,
      'lawValue': 5000000,
      'lawNoSo': 'SO-101',
      'sbValue': 0,
      'sbNoSo': '',
      'sofaQty': 1,
      'sofaValue': 4160000,
      'sofaNoSo': '124',
      'bedValue': 1200000,
      'bedNoSo': 'BED-9',
    });

    expect(tags.length, 3);
    expect(tags[0]['label'], 'Lawrence • OS: 0.5 • NH: 1 • SO: SO-101');
    expect(tags[1]['label'], 'Sofa • Qty: 1 • SO: 124');
    expect(tags[2]['label'], 'Bedding • SO: BED-9');
  });

  testWidgets('Data Penjualan shows single Add button, Rp prefix, and product summary badges',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReportScreen(
          apiService: mockApiService,
          storageService: mockStorageService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to "Data Penjualan" tab
    await tester.tap(find.text('Data Penjualan'));
    await tester.pumpAndSettle();

    // Must only have ONE 'Add' button (in banner, not duplicated in AppBar)
    expect(find.text('Add'), findsOneWidget);

    // Transaction card amount must include 'Rp ' prefix
    expect(find.text('Rp 7.160.000'), findsWidgets);

    // Transaction card displays compact brand/SO summary tags without needing to tap into modal
    expect(find.text('Lawrence • OS: 0.5 • SO: SO-101'), findsOneWidget);
    expect(find.text('Sofa • Qty: 1 • SO: 124'), findsOneWidget);
  });
}
