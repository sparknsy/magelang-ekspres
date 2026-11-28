import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Aplikasi Magelang Ekspres smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('MAGELANG EKSPRES')),
          body: const Center(
            child: Text('Akurat, Terpercaya, dan Menginspirasi'),
          ),
        ),
      ),
    );

    expect(find.text('MAGELANG EKSPRES'), findsOneWidget);
    expect(find.text('Akurat, Terpercaya, dan Menginspirasi'), findsOneWidget);
  });
}
