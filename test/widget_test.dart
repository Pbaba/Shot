
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shot/app/app.dart';

void main() {
  testWidgets('Shot app launches and displays the home screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: ShotApp(),
      ),
    );

    expect(find.text('Shot - Keep what matters.'), findsOneWidget);
  });

  testWidgets('Shot app uses the correct application title',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: ShotApp(),
      ),
    );

    expect(find.text('Shot - Keep what matters.'), findsOneWidget);
  });
}
