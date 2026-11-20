// ===== E-10: BACK STAYS IN THE GAME (the app shell) =====
// Kept in its own file: it pumps the whole app, whose game keeps running
// timers that would hold up the scene tests after it.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the app tells Android that it handles Back itself', (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c);
      return null;
    });
    await tester.pumpWidget(const WiggleApp());
    expect(calls.where((c) => c.method == 'SystemNavigator.setFrameworkHandlesBack' && c.arguments == true), isNotEmpty);
    await tester.pumpWidget(const SizedBox()); // dispose before the test ends
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

}
