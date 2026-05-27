import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ktest/main.dart';

void main() {
  testWidgets('App renders with title', (WidgetTester tester) async {
    await tester.pumpWidget(const ZenohExampleApp());

    expect(find.text('Zenoh Pub/Sub (Rust)'), findsOneWidget);
    expect(find.text('Disconnected'), findsOneWidget);
  });
}
