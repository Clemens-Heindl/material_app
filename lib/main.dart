import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'firestore.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await Firestore().ensureCategories();
  runApp(const InventoryApp());
}

class InventoryApp extends StatelessWidget {
  const InventoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Materialverwaltung',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Materialverwaltung'),
      ),
      body: StreamBuilder<List<String>>(
        stream: Firestore().watchCategories(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Fehler: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final categories = snapshot.data!;
          if (categories.isEmpty) {
            return const Center(child: Text('Keine Kategorien vorhanden'));
          }
          return ListView.separated(
            itemCount: categories.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) =>
                CategoryTile(category: categories[index]),
          );
        },
      ),
    );
  }
}

/// Category row that opens the category's item list in a full screen page.
class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.category});

  final String category;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.inventory_2_outlined),
      title: Text(category),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => CategoryPage(category: category),
        ),
      ),
    );
  }
}

/// Full screen list of all items in one category.
class CategoryPage extends StatelessWidget {
  const CategoryPage({super.key, required this.category});

  final String category;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(category),
      ),
      body: StreamBuilder<List<ItemData>>(
        stream: Firestore().watchItems(category),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Fehler: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data!;
          if (items.isEmpty) {
            return const Center(child: Text('Keine Gegenstände'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) => ItemTile(item: items[index]),
          );
        },
      ),
    );
  }
}

class ItemTile extends StatelessWidget {
  const ItemTile({super.key, required this.item});

  final ItemData item;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: DamageIcon(damage: item.damage),
      // Long names and descriptions are cut off so narrow screens stay tidy.
      title: Text(
        item.quantity > 1 ? '${item.quantity}x ${item.name}' : item.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: item.description.isEmpty
          ? null
          : Text(
              item.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
      trailing: StatusTag(status: item.status),
    );
  }
}

/// Green tick (0), orange warning (1) or red prohibited sign (2).
class DamageIcon extends StatelessWidget {
  const DamageIcon({super.key, required this.damage});

  final int damage;

  @override
  Widget build(BuildContext context) {
    return switch (damage) {
      1 => const Icon(Icons.warning, color: Colors.orange),
      2 => const Icon(Icons.block, color: Colors.red),
      _ => const Icon(Icons.check_circle, color: Colors.green),
    };
  }
}

/// Small colored label showing the item's status.
class StatusTag extends StatelessWidget {
  const StatusTag({super.key, required this.status});

  final String status;

  static const Map<String, Color> _colors = {
    'Verfügbar': Colors.grey,
    'Persönlich': Colors.purple,
    'Bieber': Colors.brown,
    'WiWö': Colors.yellow,
    'GusP': Colors.green,
    'CaEx': Colors.blue,
    'RaRo': Colors.red,
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[status] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 12,
          // Dark text on yellow for readability, white everywhere else.
          color: color == Colors.yellow ? Colors.black : Colors.white,
        ),
      ),
    );
  }
}
