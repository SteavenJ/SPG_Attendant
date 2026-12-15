import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:spg_attendant/screens/report_screen.dart';
import 'package:spg_attendant/services/api_service.dart';
import 'package:spg_attendant/services/storage_service.dart';

class MockApiService extends Mock implements ApiService {}

class MockStorageService extends Mock implements StorageService {}

void main() {
  test('formatWhatsAppTransactionSummary formats non-zero brands cleanly', () {
    final text = ReportScreen.formatWhatsAppTransactionSummary({
      'id': '16',
      'nama': 'SURI SARTIKA SARI',
      'toko': 'CBS',
      'tanggal': '2026-12-14',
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
    });

    expect(text, contains('*LAPORAN PENJUALAN SPG*'));
    expect(text, contains('SURI SARTIKA SARI (ID 16)'));
    expect(text, contains('Toko: CBS'));
    expect(text, contains('Lawrence: Rp 3.000.000 (OS: 0.5 | No SO: SO-101)'));
    expect(text, contains('Sofa: Rp 4.160.000 (Qty: 1 | No SO: 124)'));
    expect(text, isNot(contains('Superbed')));
    expect(text, isNot(contains('Bedding')));
    expect(text, contains('*Total Penjualan: Rp 7.160.000*'));
  });

  test('formatAdminIncentiveCsv outputs RFC-4180 CSV with header and escaped fields', () {
    final csv = ReportScreen.formatAdminIncentiveCsv([
      {
        'empId': '16',
        'name': 'SURI, SARTIKA',
        'toko': 'CBS',
        'txCount': 6,
        'salesAmount': 24960000,
        'storePct': 29.4,
        'rate': 0.0,
        'valueIncentiveRp': 0,
        'lawOs': 2.5,
        'lawNh': 0,
        'sofa': 1,
        'qtyIncentiveRp': 147500,
        'totalIncentiveRp': 147500,
      },
    ], '2026-12');

    final lines = csv.trim().split('\n');
    expect(lines.length, 2);
    expect(lines[0], startsWith('Rank,ID SPG,Nama SPG,Toko,Transaksi,Omset (Rp)'));
    expect(lines[1], '1,16,"SURI, SARTIKA",CBS,6,24960000,29.4,0,0,2.5,0,1,147500,147500');
  });

  testWidgets('Salin Rekap WA button in transaction detail modal copies summary to clipboard',
      (WidgetTester tester) async {
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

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

    // Open transaction detail modal
    final itemTagFinder = find.text('Sofa • Qty: 1 • SO: 124');
    await tester.ensureVisible(itemTagFinder);
    await tester.pumpAndSettle();
    await tester.tap(itemTagFinder);
    await tester.pumpAndSettle();

    expect(find.text('Rincian Produk Terjual'), findsOneWidget);

    final copyBtn = find.text('Salin Rekap WA');
    await tester.scrollUntilVisible(
      copyBtn,
      200.0,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(copyBtn, findsOneWidget);
    await tester.tap(copyBtn);
    await tester.pumpAndSettle();

    expect(copiedText, isNotNull);
    expect(copiedText, contains('Sofa: Rp 4.160.000'));
    expect(copiedText, contains('No SO: 124'));
  });
}
