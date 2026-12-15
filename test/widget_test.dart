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
    expect(find.text('Materialraum'), findsOneWidget);
    expect(find.byIcon(Icons.warning), findsOneWidget);
  });
}
