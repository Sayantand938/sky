import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_app.dart';

import 'helpers/fake_sky_backend.dart';
import 'helpers/fake_sky_engine.dart';

void main() {
  testWidgets('app opens the chat screen with Sky', (tester) async {
    await tester.pumpWidget(
      skyTestApp(FakeSkyEngine(FakeSkyBackend((_) async => 'hi'))),
    );

    expect(find.text('Sky'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Message Sky'), findsOneWidget);
    expect(find.text('No messages yet — say hi to Sky!'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
  });
}
