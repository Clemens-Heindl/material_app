import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  /// Scout green used as the seed for the whole color scheme.
  static const Color _seed = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(seedColor: _seed);
    return MaterialApp(
      title: 'Materialverwaltung',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colors,
        scaffoldBackgroundColor: colors.surfaceContainerLowest,
        appBarTheme: AppBarTheme(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: colors.onPrimary,
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.outlineVariant),
          ),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
        floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
        ),
      ),
      home: const HomePage(),
    );
  }
}

/// Spacing used for all page padding and gaps between cards.
const double spacing = 16;

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Categories>(
      stream: Firestore().watchCategories(),
      builder: (context, snapshot) {
        final categories = snapshot.data;
        return Scaffold(
          appBar: AppBar(title: const Text('Materialverwaltung')),
          floatingActionButton: categories == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _addCategory(context, categories),
                  icon: const Icon(Icons.add),
                  label: const Text('Kategorie'),
                ),
          body: switch (snapshot) {
            AsyncSnapshot(hasError: true) => EmptyState(
              icon: Icons.error_outline,
              text: 'Fehler: ${snapshot.error}',
            ),
            AsyncSnapshot(hasData: false) => const Center(
              child: CircularProgressIndicator(),
            ),
            _ when categories!.all.isEmpty => const EmptyState(
              icon: Icons.inventory_2_outlined,
              text: 'Keine Kategorien vorhanden',
            ),
            _ => GridView.builder(
              // Bottom padding keeps the last row clear of the button.
              padding: const EdgeInsets.fromLTRB(
                spacing,
                spacing,
                spacing,
                spacing + 80,
              ),
              // Two columns on phones, more on wider screens.
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisExtent: 150,
                crossAxisSpacing: spacing,
                mainAxisSpacing: spacing,
              ),
              itemCount: categories.all.length,
              itemBuilder: (context, index) => CategoryCard(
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
      builder: (context) =>
          CategoryNameDialog(title: 'Neue Kategorie', existing: categories.all),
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

/// Card for one category showing its icon, name and item count.
/// Tapping opens the category's items; the menu edits or deletes it.
/// Essential categories are marked with a lock and need the admin password.
class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.category,
    required this.categories,
  });

  final String category;
  final Categories categories;

  /// Icons for the default categories, custom ones get a generic box.
  static const Map<String, IconData> _icons = {
    'Zelte': Icons.festival,
    'Überzelte': Icons.roofing,
    'Zwischenzelte': Icons.night_shelter,
    'Zeltzubehör': Icons.hardware,
    'Kochutensilien': Icons.soup_kitchen,
    'Hygienematerial': Icons.clean_hands,
    'Werkzeuge': Icons.construction,
    'Sonstiges': Icons.category,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final essential = categories.isEssential(category);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => CategoryPage(category: category),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(spacing, spacing, 4, spacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _icons[category] ?? Icons.inventory_2_outlined,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const Spacer(),
                  _menu(context),
                ],
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: StreamBuilder<List<ItemData>>(
                      stream: Firestore().watchItems(category),
                      builder: (context, snapshot) {
                        final count =
                            snapshot.data?.fold<int>(
                              0,
                              (sum, item) => sum + item.quantity,
                            ) ??
                            0;
                        return Text(
                          count == 1 ? '1 Gegenstand' : '$count Gegenstände',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        );
                      },
                    ),
                  ),
                  if (essential)
                    Padding(
                      // Centers the lock under the menu button above it.
                      padding: const EdgeInsets.only(right: 16),
                      child: Tooltip(
                        message: 'Geschützte Kategorie',
                        child: Icon(
                          Icons.lock_outline,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    return PopupMenuButton<_CategoryAction>(
      tooltip: 'Optionen',
      onSelected: (action) => _onAction(context, action),
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _CategoryAction.edit,
          child: ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('Bearbeiten'),
          ),
        ),
        PopupMenuItem(
          value: _CategoryAction.delete,
          child: ListTile(
            leading: Icon(Icons.delete_outline),
            title: Text('Löschen'),
          ),
        ),
      ],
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
      builder: (context) => ConfirmDeleteDialog(
        title: 'Kategorie löschen?',
        text:
            '„$category“ und alle darin enthaltenen Gegenstände werden '
            'endgültig gelöscht.',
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

/// Asks to confirm a deletion and returns true when confirmed.
class ConfirmDeleteDialog extends StatelessWidget {
  const ConfirmDeleteDialog({
    super.key,
    required this.title,
    required this.text,
  });

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: Text(text),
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
    );
  }
}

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
            decoration: InputDecoration(
              labelText: 'Passwort',
              errorText: _error,
            ),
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
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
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
    if (name == 'categories' ||
        (name.startsWith('__') && name.endsWith('__'))) {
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
      appBar: AppBar(title: Text(category)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addItem(context),
        icon: const Icon(Icons.add),
        label: const Text('Gegenstand'),
      ),
      body: StreamBuilder<List<ItemData>>(
        stream: Firestore().watchItems(category),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return EmptyState(
              icon: Icons.error_outline,
              text: 'Fehler: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data!;
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.inventory_2_outlined,
              text: 'Keine Gegenstände in dieser Kategorie',
            );
          }
          return ListView.separated(
            // Bottom padding keeps the last card clear of the button.
            padding: const EdgeInsets.fromLTRB(
              spacing,
              spacing,
              spacing,
              spacing + 80,
            ),
            itemCount: items.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) =>
                Card(child: ItemTile(item: items[index])),
          );
        },
      ),
    );
  }

  Future<void> _addItem(BuildContext context) async {
    final item = await showDialog<ItemData>(
      context: context,
      builder: (context) => ItemDialog(category: category),
    );
    if (item == null || !context.mounted) return;
    await runWithErrorMessage(context, () => Firestore().addItem(item));
  }
}

/// Asks for the data of a new item, or edits [item] when given, and returns
/// the result, or null when cancelled. New items start with the default
/// status and damage; edited items keep theirs. Single item categories such
/// as tents always get quantity 1, all others ask for it.
class ItemDialog extends StatefulWidget {
  const ItemDialog({super.key, required this.category, this.item});

  final String category;
  final ItemData? item;

  @override
  State<ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<ItemDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.item?.name,
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.item?.description,
  );
  late final TextEditingController _quantity = TextEditingController(
    text: widget.item?.quantity.toString(),
  );
  String? _nameError;
  String? _quantityError;

  bool get _askQuantity => !singleItemCategories.contains(widget.category);

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final quantity = _askQuantity ? int.tryParse(_quantity.text) : 1;
    setState(() {
      _nameError = name.isEmpty ? 'Bitte einen Namen eingeben' : null;
      _quantityError = quantity == null || quantity < 1
          ? 'Bitte eine Anzahl von mindestens 1 eingeben'
          : null;
    });
    if (_nameError != null || _quantityError != null) return;
    final item = widget.item;
    Navigator.of(context).pop(
      ItemData(
        id: item?.id ?? '',
        name: name,
        category: widget.category,
        description: _description.text.trim(),
        quantity: quantity!,
        status: item?.status ?? itemStatuses.first,
        damage: item?.damage ?? 0,
        damageDescription: item?.damageDescription ?? '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.item == null ? 'Neuer Gegenstand' : 'Gegenstand bearbeiten',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Name',
                errorText: _nameError,
              ),
            ),
            if (_askQuantity) ...[
              const SizedBox(height: spacing),
              TextField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Anzahl',
                  errorText: _quantityError,
                ),
              ),
            ],
            const SizedBox(height: spacing),
            TextField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Beschreibung (optional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.item == null ? 'Hinzufügen' : 'Speichern'),
        ),
      ],
    );
  }
}

/// Large icon with a short message, used for empty lists and errors.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(spacing * 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: spacing),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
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
      subtitle: item.description.isEmpty && item.damage == 0
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.description.isNotEmpty)
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (item.damage > 0)
                  Text(
                    '${damageLabels[item.damage]}: ${item.damageDescription}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: DamageIcon.colorFor(item.damage),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusTag(status: item.status),
          PopupMenuButton<_ItemAction>(
            tooltip: 'Optionen',
            onSelected: (action) => switch (action) {
              _ItemAction.edit => _edit(context),
              _ItemAction.delete => _delete(context),
              _ItemAction.writeReport => _editReport(context),
              _ItemAction.deleteReport => _deleteReport(context),
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _ItemAction.writeReport,
                child: ListTile(
                  leading: const Icon(Icons.report_outlined),
                  title: Text(
                    item.damage == 0
                        ? 'Schadensmeldung schreiben'
                        : 'Schadensmeldung bearbeiten',
                  ),
                ),
              ),
              if (item.damage > 0)
                const PopupMenuItem(
                  value: _ItemAction.deleteReport,
                  child: ListTile(
                    leading: Icon(Icons.healing_outlined),
                    title: Text('Schadensmeldung löschen'),
                  ),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: _ItemAction.edit,
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Bearbeiten'),
                ),
              ),
              PopupMenuItem(
                value: _ItemAction.delete,
                child: ListTile(
                  leading: Icon(Icons.delete_outline),
                  title: Text('Löschen'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context) async {
    final edited = await showDialog<ItemData>(
      context: context,
      builder: (context) => ItemDialog(category: item.category, item: item),
    );
    if (edited == null || !context.mounted) return;
    await runWithErrorMessage(context, () => Firestore().updateItem(edited));
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ConfirmDeleteDialog(
        title: 'Gegenstand löschen?',
        text: '„${item.name}“ wird endgültig gelöscht.',
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await runWithErrorMessage(context, () => Firestore().deleteItem(item));
  }

  /// Writes a new damage report or edits the existing one.
  Future<void> _editReport(BuildContext context) async {
    final report = await showDialog<DamageReport>(
      context: context,
      builder: (context) => DamageReportDialog(item: item),
    );
    if (report == null || !context.mounted) return;
    await runWithErrorMessage(
      context,
      () =>
          Firestore().setDamageReport(item, report.damage, report.description),
    );
  }

  /// Removes the damage report, which makes the item functional again.
  Future<void> _deleteReport(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ConfirmDeleteDialog(
        title: 'Schadensmeldung löschen?',
        text:
            '„${item.name}“ gilt danach wieder als '
            '${damageLabels[0]}.',
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await runWithErrorMessage(
      context,
      () => Firestore().setDamageReport(item, 0, ''),
    );
  }
}

enum _ItemAction { writeReport, deleteReport, edit, delete }

typedef DamageReport = ({int damage, String description});

/// Asks for the damage state (1 or 2) and a short description of a damage
/// report, prefilled with the item's existing report if it has one.
class DamageReportDialog extends StatefulWidget {
  const DamageReportDialog({super.key, required this.item});

  final ItemData item;

  @override
  State<DamageReportDialog> createState() => _DamageReportDialogState();
}

class _DamageReportDialogState extends State<DamageReportDialog> {
  late int _damage = widget.item.damage == 0 ? 1 : widget.item.damage;
  late final TextEditingController _description = TextEditingController(
    text: widget.item.damageDescription,
  );
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final description = _description.text.trim();
    if (description.isEmpty) {
      setState(() => _error = 'Bitte den Schaden kurz beschreiben');
      return;
    }
    Navigator.of(context)
        .pop<DamageReport>((damage: _damage, description: description));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.item.damage == 0
            ? 'Schadensmeldung schreiben'
            : 'Schadensmeldung bearbeiten',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.item.name,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: spacing),
            SegmentedButton<int>(
              segments: [
                for (final damage in [1, 2])
                  ButtonSegment(
                    value: damage,
                    label: Text(damageLabels[damage]!),
                    icon: DamageIcon(damage: damage),
                  ),
              ],
              selected: {_damage},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  setState(() => _damage = selection.single),
            ),
            const SizedBox(height: spacing),
            TextField(
              controller: _description,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: 'Beschreibung des Schadens',
                errorText: _error,
              ),
            ),
          ],
        ),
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

/// Green tick (0), orange warning (1) or red prohibited sign (2).
class DamageIcon extends StatelessWidget {
  const DamageIcon({super.key, required this.damage});

  final int damage;

  /// Color of a damage state, also used for the damage report text.
  static Color colorFor(int damage) => switch (damage) {
    1 => Colors.orange.shade800,
    2 => Colors.red.shade700,
    _ => Colors.green,
  };

  @override
  Widget build(BuildContext context) {
    final icon = switch (damage) {
      1 => Icons.warning,
      2 => Icons.block,
      _ => Icons.check_circle,
    };
    return Icon(icon, color: colorFor(damage));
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          // Dark text on yellow for readability, white everywhere else.
          color: color == Colors.yellow ? Colors.black : Colors.white,
        ),
      ),
    );
  }
}
