import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cheesemoment_wedding/app.dart';

void main() {
  testWidgets('App launches successfully', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: WeddingSnapApp(),
      ),
    );

    // Verify the home screen shows
    expect(find.text('WeddingSnap'), findsOneWidget);
  });
}
