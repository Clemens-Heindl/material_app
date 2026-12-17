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

  testWidgets('Tapping an ItemTile shows long texts in full', (tester) async {
    final item = ItemData(
      name: 'Lampenöl, Impregnierzeug, kleine Gaskartuschen und noch mehr',
      category: 'Sonstiges',
      description: '',
      location: 'M05-2',
      status: 'Verfügbar',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ItemTile(item: item)),
      ),
    );
    Text name() => tester.widget<Text>(find.text(item.name));

    expect(name().maxLines, 1);
    await tester.tap(find.text(item.name));
    await tester.pump();
    expect(name().maxLines, isNull);
    await tester.tap(find.text(item.name));
    await tester.pump();
    expect(name().maxLines, 1);
  });

  testWidgets('ItemTile shows the day an item was checked out', (
    tester,
  ) async {
    final item = ItemData(
      name: 'Kohte',
      category: 'Zelte',
      description: '',
      location: '',
      status: 'GuSp',
      borrowedOn: DateTime(2026, 3, 7),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ItemTile(item: item)),
      ),
    );

    expect(find.text('GuSp · 07.03'), findsOneWidget);
  });

  testWidgets('ItemTile shows who reported a damage and when', (
    tester,
  ) async {
    final item = ItemData(
      name: 'Kohte',
      category: 'Zelte',
      description: '',
      location: '',
      status: 'Verfügbar',
      damage: 1,
      damageDescription: 'Riss',
      damageReporter: 'Anna-Lena Muster',
      damageReportedOn: DateTime(2026, 12, 1),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ItemTile(item: item)),
      ),
    );

    expect(find.text('Gemeldet von Anna-Lena M. am 01.12'), findsOneWidget);
  });
}
