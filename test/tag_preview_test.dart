import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_app/main.dart';

void main() {
  testWidgets('tag preview', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 150));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32))),
      home: Scaffold(body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final g in ['Persönlich', 'WiWö', 'CaEx']) BorrowerChip(borrower: g, onDeleted: () {}),
            IconButton(onPressed: () {}, icon: const Icon(Icons.add), style: IconButton.styleFrom(backgroundColor: Colors.green.shade100)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final s in StatusTag.colors.keys) StatusTag(status: s)]),
        ]),
      )),
    ));
    await expectLater(find.byType(Scaffold), matchesGoldenFile('tag_preview.png'));
  });
}
