import 'package:flutter_test/flutter_test.dart';
import 'package:souqna/main.dart';

void main() {
  testWidgets('setup screen explains required configuration', (tester) async {
    await tester.pumpWidget(const SetupRequiredApp());
    expect(find.text('سوقنا | SOUQNA'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });
}
