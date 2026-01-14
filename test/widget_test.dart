import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:glacial_hubble/main.dart';

void main() {
  setUp(() async {
    await initializeDateFormatting('ja_JP');
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Schedule app smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ScheduleApp());
    await tester.pumpAndSettle();

    // Verify that our title is present.
    expect(find.text('案件スケジュール'), findsOneWidget);
    
    // Verify that projects are displayed
    expect(find.text('案件A'), findsOneWidget);
  });
}
