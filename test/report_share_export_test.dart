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

  test('formatAdminIncentiveCsv supports semicolon delimiter and Excel/Sheets Tab-separated format', () {
    final rows = [
      {
        'empId': '16',
        'name': 'SURI; SARTIKA\tA',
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
    ];

    final semicolonCsv = ReportScreen.formatAdminIncentiveCsv(
      rows,
      '2026-12',
      delimiter: ';',
    );
    final semiLines = semicolonCsv.trim().split('\n');
    expect(semiLines[0], startsWith('Rank;ID SPG;Nama SPG;Toko;Transaksi;Omset (Rp)'));
    expect(semiLines[1], contains('1;16;"SURI; SARTIKA\tA";CBS;6;24960000'));

    final tsv = ReportScreen.formatAdminIncentiveCsv(
      rows,
      '2026-12',
      delimiter: '\t',
    );
    final tsvLines = tsv.trim().split('\n');
    expect(tsvLines[0], startsWith('Rank\tID SPG\tNama SPG\tToko\tTransaksi\tOmset (Rp)'));
    expect(tsvLines[1], startsWith('1\t16\tSURI; SARTIKA A\tCBS\t6\t24960000'));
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

  testWidgets('Admin Export CSV dialog offers Tab Excel/Sheets default and delimiter switches',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
    final now = DateTime.now();
    final currPeriod = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    when(() => mockStorageService.getSavedEmployeeId())
        .thenAnswer((_) async => null);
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
          'isAdmin': true,
          'periode': currPeriod,
          'podium': [
            {'rank': 1, 'toko': 'CBS', 'target': 85000000, 'actual': 85000000},
          ],
          'leaderboard': const [],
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
              'tanggal': '$currPeriod-14',
              'periode': currPeriod,
              'id': '16',
              'nama': 'SURI SARTIKA SARI',
              'toko': 'CBS',
              'lawQtyOs': 1,
              'lawValue': 10000000,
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

    // Enter Admin ID 101 and unlock with PIN 3838
    await tester.enterText(find.byType(TextFormField).first, '101');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '3838');
    await tester.pumpAndSettle();

    // Go to Pencapaian Toko and open Export CSV dialog
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pencapaian Toko').first);
    await tester.pumpAndSettle();

    final exportBtn = find.text('Export CSV');
    await tester.scrollUntilVisible(
      exportBtn,
      300.0,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(exportBtn);
    await tester.pumpAndSettle();

    // Verify separator options exist and Tab (Excel/Sheets) is selected by default
    expect(find.text('Excel / Sheets (Tab)'), findsOneWidget);
    expect(find.text('CSV Titik Koma (;)'), findsOneWidget);
    expect(find.text('CSV Koma (,)'), findsOneWidget);

    // Switch to CSV Titik Koma (;) -> button updates to Salin CSV
    await tester.tap(find.text('CSV Titik Koma (;)'));
    await tester.pumpAndSettle();
    expect(find.text('Salin CSV'), findsOneWidget);

    // Switch back to Excel / Sheets (Tab) -> button updates to Salin untuk Excel/Sheets
    await tester.tap(find.text('Excel / Sheets (Tab)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salin untuk Excel/Sheets'));
    await tester.pumpAndSettle();

    expect(copiedText, isNotNull);
    expect(copiedText, contains('Rank\tID SPG\tNama SPG'));
    expect(copiedText, contains('1\t16\tSURI SARTIKA SARI\tCBS'));
  });
}
