import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:material_app/firestore.dart';
import 'package:material_app/main.dart';

void main() {
  testWidgets('ItemTile shows status tag and damage icon', (tester) async {
    final item = ItemData(
      name: 'Kohte',
      category: 'Zelte',
      description: '',
      location: 'Materialraum',
      status: 'CaEx',
      damage: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ItemTile(item: item)),
      ),
    );

    expect(find.text('Kohte'), findsOneWidget);
    expect(find.text('CaEx'), findsOneWidget);
    expect(find.textContaining('Materialraum'), findsOneWidget);
    expect(find.byIcon(Icons.warning), findsOneWidget);
  });

  testWidgets('ItemTile shows unlimited items by name only', (tester) async {
    final item = ItemData(
      name: 'Teller',
      category: 'Kochutensilien',
      description: '',
      location: 'G02-5',
      status: 'Verfügbar',
      quantity: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ItemTile(item: item)),
      ),
    );

    expect(find.text('Teller'), findsOneWidget);
    expect(item.countedQuantity, 1);
  });
}
