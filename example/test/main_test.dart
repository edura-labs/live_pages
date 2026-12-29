// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live_pages_example/main.dart';

void main() => testWidgets('a new payment comes in above without moving the list', (tester) async {
      await tester.pumpWidget(const ExampleApp());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Payment 200'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pump();
      final before = tester.getTopLeft(find.text('Payment 194'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.getTopLeft(find.text('Payment 194')), before);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Payment 201'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
