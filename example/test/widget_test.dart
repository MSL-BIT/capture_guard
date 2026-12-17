import 'package:flutter_test/flutter_test.dart';
import 'package:capture_guard/capture_guard.dart';
import 'package:capture_guard_example/main.dart';

void main() {
  testWidgets('starts unprotected', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    expect(find.text('Protect this app'), findsOneWidget);
    expect(CaptureGuard.isEnabled, isFalse);
  });
}
