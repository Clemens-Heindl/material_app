import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'firestore.dart';
import 'secrets.dart';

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
    return StreamBuilder<Categories>(
      stream: Firestore().watchCategories(),
      builder: (context, snapshot) {
        final categories = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Theme.of(context).colorScheme.inversePrimary,
            title: const Text('Materialverwaltung'),
          ),
          floatingActionButton: categories == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _addCategory(context, categories),
                  icon: const Icon(Icons.add),
                  label: const Text('Kategorie'),
                ),
          body: switch (snapshot) {
            AsyncSnapshot(hasError: true) =>
              Center(child: Text('Fehler: ${snapshot.error}')),
            AsyncSnapshot(hasData: false) =>
              const Center(child: CircularProgressIndicator()),
            _ when categories!.all.isEmpty =>
              const Center(child: Text('Keine Kategorien vorhanden')),
            _ => ListView.separated(
                // Bottom padding keeps the last tile clear of the button.
                padding: const EdgeInsets.only(bottom: 88),
                itemCount: categories.all.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) => CategoryTile(
                  category: categories.all[index],
                  categories: categories,
                ),
              ),
          },
        );
      },
    );
  }

  Future<void> _addCategory(BuildContext context, Categories categories) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => CategoryNameDialog(
        title: 'Neue Kategorie',
        existing: categories.all,
      ),
    );
    if (name == null || !context.mounted) return;
    await runWithErrorMessage(context, () => Firestore().addCategory(name));
  }
}

/// Runs a Firestore action and shows a German error message if it fails.
Future<void> runWithErrorMessage(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Fehler: $e')));
  }
}

/// Category row that opens the category's item list in a full screen page.
/// Its menu edits or deletes the category; essential categories additionally
/// require the admin password.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.category,
    required this.categories,
  });

  final String category;
  final Categories categories;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.inventory_2_outlined),
      title: Text(category),
      trailing: PopupMenuButton<_CategoryAction>(
        tooltip: 'Optionen',
        onSelected: (action) => _onAction(context, action),
        itemBuilder: (context) => const [
          PopupMenuItem(
            value: _CategoryAction.edit,
            child: ListTile(
              leading: Icon(Icons.edit),
              title: Text('Bearbeiten'),
            ),
          ),
          PopupMenuItem(
            value: _CategoryAction.delete,
            child: ListTile(
              leading: Icon(Icons.delete),
              title: Text('Löschen'),
            ),
          ),
        ],
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => CategoryPage(category: category),
        ),
      ),
    );
  }

  Future<void> _onAction(BuildContext context, _CategoryAction action) async {
    if (categories.isEssential(category)) {
      final unlocked = await showDialog<bool>(
        context: context,
        builder: (context) => const AdminPasswordDialog(),
      );
      if (unlocked != true || !context.mounted) return;
    }
    switch (action) {
      case _CategoryAction.edit:
        await _rename(context);
      case _CategoryAction.delete:
        await _delete(context);
    }
  }

  Future<void> _rename(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => CategoryNameDialog(
        title: 'Kategorie bearbeiten',
        initialName: category,
        existing: categories.all.where((c) => c != category).toList(),
      ),
    );
    if (name == null || name == category || !context.mounted) return;
    await runWithErrorMessage(
      context,
      () => Firestore().renameCategory(category, name),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kategorie löschen?'),
        content: Text(
          '„$category“ und alle darin enthaltenen Gegenstände werden '
          'endgültig gelöscht.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await runWithErrorMessage(
      context,
      () => Firestore().deleteCategory(category),
    );
  }
}

enum _CategoryAction { edit, delete }

/// Asks for the admin password and returns true once it was entered
/// correctly, or null when cancelled.
class AdminPasswordDialog extends StatefulWidget {
  const AdminPasswordDialog({super.key});

  @override
  State<AdminPasswordDialog> createState() => _AdminPasswordDialogState();
}

class _AdminPasswordDialogState extends State<AdminPasswordDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    // An empty configured password never unlocks anything.
    if (adminPassword.isEmpty || _controller.text != adminPassword) {
      setState(() => _error = 'Falsches Passwort');
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Admin-Passwort'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Diese Kategorie ist geschützt. Zum Bearbeiten oder Löschen '
            'wird das Admin-Passwort benötigt.',
          ),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.visiblePassword,
            decoration:
                InputDecoration(labelText: 'Passwort', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Entsperren')),
      ],
    );
  }
}

/// Asks for a category name and returns it, or null when cancelled.
class CategoryNameDialog extends StatefulWidget {
  const CategoryNameDialog({
    super.key,
    required this.title,
    required this.existing,
    this.initialName = '',
  });

  final String title;

  /// Names that are already taken.
  final List<String> existing;
  final String initialName;

  @override
  State<CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<CategoryNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Returns a German error message, or null if the name is valid.
  /// The name becomes a Firestore collection id, hence the extra rules.
  String? _validate(String name) {
    if (name.isEmpty) return 'Bitte einen Namen eingeben';
    if (name.contains('/')) return 'Der Name darf kein „/“ enthalten';
    if (name == 'categories' || (name.startsWith('__') && name.endsWith('__'))) {
      return 'Dieser Name ist nicht erlaubt';
    }
    final lower = name.toLowerCase();
    if (widget.existing.any((c) => c.toLowerCase() == lower)) {
      return 'Diese Kategorie gibt es bereits';
    }
    return null;
  }

  void _submit() {
    final name = _controller.text.trim();
    final error = _validate(name);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: 'Name', errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Speichern')),
      ],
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
