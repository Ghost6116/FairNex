import 'package:flutter_test/flutter_test.dart';
import 'package:user_app/main.dart';

void main() {
  testWidgets('the app starts', (tester) async {
    await tester.pumpWidget(const FairNexApp());

    expect(find.text('FairNex'), findsOneWidget);
  });
}
