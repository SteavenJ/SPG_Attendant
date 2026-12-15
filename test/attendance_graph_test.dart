import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spg_attendant/widgets/attendance_graph.dart';

void main() {
  testWidgets('AttendanceGraph renders 7 barGroups, weekday labels, and top hour labels',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttendanceGraph(
            weeklyHours: const {
              1: 9.1,
              2: 1.7,
              3: 0.0,
              4: 0.0,
              5: 0.0,
              6: 0.0,
              7: 0.0,
            },
            cardColor: const Color(0xFF1E293B),
            textColor: Colors.white,
            todayWeekday: 2,
            isIndonesian: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final barChartFinder = find.byType(BarChart);
    expect(barChartFinder, findsOneWidget);

    final barChart = tester.widget<BarChart>(barChartFinder);
    expect(barChart.data.barGroups.length, 7);
    expect(barChart.data.barGroups[0].barRods.first.toY, 9.1);
    expect(barChart.data.barGroups[1].barRods.first.toY, 1.7);

    // X-axis weekday labels
    for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
      expect(find.text(day), findsOneWidget);
    }

    // Top hour labels for non-zero days
    expect(find.text('9.1h'), findsOneWidget);
    expect(find.text('1.7h'), findsOneWidget);
  });
}
