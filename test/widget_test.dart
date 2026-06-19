import 'package:flutter_test/flutter_test.dart';

import 'package:baby_meal_tracker/main.dart';

void main() {
  testWidgets('App landing page smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify that the title of the app is present.
    expect(find.text('NuBaby'), findsOneWidget);
    expect(find.text('AI-Powered Pediatric Nutrition Tracker'), findsOneWidget);
  });
}

