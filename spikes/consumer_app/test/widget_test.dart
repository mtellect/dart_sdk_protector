import 'package:flutter_test/flutter_test.dart';
import 'package:consumer_app/main.dart';

void main() {
  testWidgets('ConsumerApp executes and renders protected SDK output', (WidgetTester tester) async {
    await tester.pumpWidget(const ConsumerApp());

    // Expect to find computed secret token and result text
    expect(find.textContaining('TOKEN_PROPRIETARY_SALT_DO_NOT_LEAK_XYZ123'), findsOneWidget);
    expect(find.textContaining('STATUS_AUTHENTICATED_AND_VERIFIED'), findsOneWidget);
  });
}
