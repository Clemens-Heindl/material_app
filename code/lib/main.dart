import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth.dart';
import 'firebase_options.dart';
import 'firestore.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Verification emails are sent in German.
  await FirebaseAuth.instance.setLanguageCode('de');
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
      title: '81er Material App',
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
      // Above the navigator, so every page and dialog knows the user.
      builder: (context, child) => UserScopeProvider(child: child!),
      home: const AuthGate(),
    );
  }
}

/// Shown while an admin views the app as another role, to end that view.
class ViewBar extends StatelessWidget {
  const ViewBar({super.key, required this.view});

  final String view;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(spacing, 4, 8, 4),
        child: Row(
          children: [
            Icon(Icons.visibility_outlined, color: colors.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Ansicht als $view',
                style: TextStyle(color: colors.onTertiaryContainer),
              ),
            ),
            TextButton(
              onPressed: () => UserScope.setView(context, null),
              child: const Text('Beenden'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Spacing used for all page padding and gaps between cards.
const double spacing = 16;

/// Bottom navigation between damaged items, the full inventory, the age
/// group view and the members.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  // Starts on the inventory, the damage overview is on its left.
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps each page's state (e.g. the age group filter).
      body: IndexedStack(
        index: _page,
        children: const [DamagePage(), HomePage(), AgeGroupPage(), UsersPage()],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (UserScope.viewOf(context) case final view?) ViewBar(view: view),
          NavigationBar(
            selectedIndex: _page,
            onDestinationSelected: (page) => setState(() => _page = page),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.report_problem_outlined),
                selectedIcon: Icon(Icons.report_problem),
                label: 'Schäden',
              ),
              NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: 'Inventar',
              ),
              NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups),
                label: 'Stufen',
              ),
              NavigationDestination(
                icon: Icon(Icons.badge_outlined),
                selectedIcon: Icon(Icons.badge),
                label: 'Mitglieder',
              ),
            ],
          ),
        ],
      ),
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
          appBar: AppBar(title: const Text('81er Material App')),
          // Only material admins create categories.
          floatingActionButton:
              categories == null || !UserScope.of(context).isMaterialAdmin
              ? null
              : FloatingActionButton.extended(
                  heroTag: 'addCategory',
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
            _ => CategoryGrid(categories: categories),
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

/// Every damaged item of all categories, Defekt first, with quick actions
/// to edit or remove the damage report or to delete the item.
class DamagePage extends StatefulWidget {
  const DamagePage({super.key});

  @override
  State<DamagePage> createState() => _DamagePageState();
}

class _DamagePageState extends State<DamagePage> {
  final Stream<List<ItemData>> _items = Firestore().watchAllItems();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Schäden')),
      body: StreamBuilder<List<ItemData>>(
        stream: _items,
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
          final damaged =
              snapshot.data!.where((item) => item.damage > 0).toList()..sort(
                (a, b) => a.damage != b.damage
                    ? b.damage.compareTo(a.damage)
                    : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              );
          if (damaged.isEmpty) {
            return const EmptyState(
              icon: Icons.check_circle_outline,
              text: 'Kein beschädigtes Material',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(spacing),
            itemCount: damaged.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) => Card(
              color: DamageIcon.backgroundFor(damaged[index].damage),
              child: ItemTile(item: damaged[index], overview: true),
            ),
          );
        },
      ),
    );
  }
}

/// Inventory of the selected age groups: the same category cards as the
/// main page, but only categories holding items of those age groups, and
/// only those items are counted and listed.
class AgeGroupPage extends StatefulWidget {
  const AgeGroupPage({super.key});

  @override
  State<AgeGroupPage> createState() => _AgeGroupPageState();
}

class _AgeGroupPageState extends State<AgeGroupPage> {
  final Set<String> _selected = {...borrowers};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Material der Stufen')),
      // Return on the left, checkout on the right.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: spacing),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FloatingActionButton.extended(
              heroTag: 'return',
              onPressed: () => _startReturn(context),
              backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
              foregroundColor: Theme.of(context)
                  .colorScheme
                  .onSecondaryContainer,
              icon: const Icon(Icons.assignment_return_outlined),
              label: const Text('Zurückgeben'),
            ),
            FloatingActionButton.extended(
              heroTag: 'checkout',
              onPressed: () => _startCheckout(context),
              icon: const Icon(Icons.shopping_basket_outlined),
              label: const Text('Ausleihen'),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Only the selected groups are shown as tags; the plus at the end
          // adds the others back. Wraps onto a second line when needed.
          Padding(
            padding: const EdgeInsets.fromLTRB(spacing, spacing, spacing, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Keep the fixed group order instead of selection order.
                for (final group in borrowers.where(_selected.contains))
                  BorrowerChip(
                    borrower: group,
                    onDeleted: () => setState(() => _selected.remove(group)),
                  ),
                if (_selected.length < borrowers.length)
                  PopupMenuButton<String>(
                    tooltip: 'Stufe hinzufügen',
                    // Same height as the compact tags next to it.
                    icon: const Icon(Icons.add, size: 16),
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .secondaryContainer,
                      fixedSize: const Size.square(28),
                      minimumSize: const Size.square(28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onSelected: (group) => setState(() => _selected.add(group)),
                    itemBuilder: (context) => [
                      for (final group in borrowers)
                        if (!_selected.contains(group))
                          PopupMenuItem(
                            value: group,
                            child: Row(
                              children: [
                                AgeGroupDot(ageGroup: group),
                                const SizedBox(width: 12),
                                Text(group),
                              ],
                            ),
                          ),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(
            child: _selected.isEmpty
                ? const EmptyState(
                    icon: Icons.filter_alt_off_outlined,
                    text: 'Bitte mindestens eine Stufe auswählen',
                  )
                : StreamBuilder<Categories>(
                    stream: Firestore().watchCategories(),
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
                      return _AgeGroupList(
                        categories: snapshot.data!,
                        statuses: Set.of(_selected),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<String?> _pickBorrower(
    BuildContext context, {
    bool returning = false,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      // Size to the content instead of the default 9/16 of the screen.
      isScrollControlled: true,
      builder: (context) => BorrowerPicker(
        title: returning ? 'Wer gibt zurück?' : 'Für wen wird ausgeliehen?',
        returning: returning,
        user: UserScope.of(context),
      ),
    );
  }

  /// Asks who checks out material first, then opens the item list for them.
  Future<void> _startCheckout(BuildContext context) async {
    final borrower = await _pickBorrower(context);
    if (borrower == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            TransferPage(borrower: borrower, returning: false),
      ),
    );
  }

  /// Asks who returns material first, then opens the list of what they have.
  /// "Alle", only offered to material admins, returns everything from
  /// everyone.
  Future<void> _startReturn(BuildContext context) async {
    final borrower = await _pickBorrower(context, returning: true);
    if (borrower == null || !context.mounted) return;
    if (borrower == BorrowerPicker.all) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => const ConfirmDeleteDialog(
          title: 'Alles zurückgeben?',
          text:
              'Damit wird sämtliches ausgeliehene Material aller Stufen '
              'zurückgegeben.',
          action: 'Zurückgeben',
        ),
      );
      if (confirmed != true || !context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final success = await runWithErrorMessage(
        context,
        () => Firestore().returnAll(),
      );
      if (success) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Alles Material wurde zurückgegeben')),
        );
      }
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => TransferPage(borrower: borrower, returning: true),
      ),
    );
  }
}

/// Bottom sheet listing Persönlich and the age groups; returns the chosen
/// one, or [all] for the admin option to return everything.
class BorrowerPicker extends StatelessWidget {
  const BorrowerPicker({
    super.key,
    required this.title,
    this.returning = false,
    required this.user,
  });

  final String title;

  /// When returning, only borrowers that currently have items are listed,
  /// plus the option [all] for material admins.
  final bool returning;

  /// The signed in user: checking out only offers whom they may check out
  /// for, and only material admins may return everything at once.
  final UserData user;

  /// Returned when the admin option for everyone was chosen.
  static const String all = 'Alle';

  @override
  Widget build(BuildContext context) {
    if (!returning) return _buildList(context, user.allowedBorrowers);
    return StreamBuilder<List<ItemData>>(
      stream: Firestore().watchAllItems(),
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (items == null) {
          return snapshot.hasError
              ? EmptyState(
                  icon: Icons.error_outline,
                  text: 'Fehler: ${snapshot.error}',
                )
              : const Padding(
                  padding: EdgeInsets.all(spacing * 2),
                  child: Center(child: CircularProgressIndicator()),
                );
        }
        // Personal items can only be returned by the one who has them.
        final statuses = {
          for (final item in items)
            if (item.status != personal || item.borrowerName == user.name)
              item.status,
        };
        return _buildList(
          context,
          borrowers.where(statuses.contains).toList(),
          anyBorrowed: items.any((item) => item.status != itemStatuses.first),
        );
      },
    );
  }

  /// Lists the [shown] borrowers; [anyBorrowed] tells whether anyone at all
  /// has material, which the admin option [all] returns.
  Widget _buildList(
    BuildContext context,
    List<String> shown, {
    bool anyBorrowed = false,
  }) {
    // Scrolls on very small screens instead of overflowing.
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(spacing, 0, spacing, 8),
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing,
                  vertical: spacing * 2,
                ),
                child: Text(
                  'Gerade gibt es nichts zurückzugeben',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final borrower in shown)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: spacing),
                leading: CircleAvatar(
                  backgroundColor: StatusTag.colors[borrower],
                  foregroundColor: StatusTag.textColorOn(
                    StatusTag.colors[borrower]!,
                  ),
                  child: Icon(
                    borrower == personal ? Icons.person : Icons.groups,
                  ),
                ),
                title: Text(borrower),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pop(borrower),
              ),
            if (returning && user.isMaterialAdmin && anyBorrowed) ...[
              const Divider(),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: spacing),
                leading: CircleAvatar(
                  backgroundColor: Theme.of(context).colorScheme.errorContainer,
                  foregroundColor: Theme.of(context)
                      .colorScheme
                      .onErrorContainer,
                  child: const Icon(Icons.admin_panel_settings_outlined),
                ),
                title: const Text('Alle'),
                subtitle: const Text('Alles von allen zurückgeben'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pop(all),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Lets a borrower (an age group or Persönlich) pick items and check them
/// out, or, when [returning], pick from what they have and return it.
/// Single items are ticked, items with a quantity get a counter.
class TransferPage extends StatefulWidget {
  const TransferPage({
    super.key,
    required this.borrower,
    required this.returning,
  });

  final String borrower;
  final bool returning;

  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  final Stream<List<ItemData>> _items = Firestore().watchAllItems();
  final Stream<Categories> _categories = Firestore().watchCategories();

  /// Chosen amount per item, keyed by [_key].
  final Map<String, int> _amounts = {};
  bool _saving = false;

  static String _key(ItemData item) => '${item.category}/${item.id}';

  /// Chosen amount, never more than currently available.
  int _amountOf(ItemData item) {
    final amount = _amounts[_key(item)] ?? 0;
    return item.unlimited ? amount : amount.clamp(0, item.quantity);
  }

  void _setAmount(ItemData item, int amount) =>
      setState(() => _amounts[_key(item)] = amount);

  /// Who the listed items currently belong to.
  String get _listedStatus =>
      widget.returning ? widget.borrower : itemStatuses.first;

  /// Whether [item] can be picked here: it has [_listedStatus], and when
  /// returning personal items, it is the user's own.
  bool _isListed(ItemData item) =>
      item.status == _listedStatus &&
      (!widget.returning ||
          item.status != personal ||
          item.borrowerName == currentUserName());

  Future<void> _submit(List<ItemData> allItems, List<ItemData> listed) async {
    final borrower = widget.borrower;
    final amounts = {
      for (final item in listed)
        if (_amountOf(item) > 0) item: _amountOf(item),
    };
    final total = amounts.values.fold(0, (sum, amount) => sum + amount);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final success = await runWithErrorMessage(
      context,
      () => widget.returning
          ? Firestore().returnItems(amounts, allItems)
          : Firestore().checkOut(
              amounts,
              borrower,
              currentUserName(),
              allItems,
            ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!success) return;
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          widget.returning
              ? '${itemCount(total)} zurückgegeben'
              : '${itemCount(total)} ${checkoutTarget(borrower)} ausgeliehen',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Categories>(
      stream: _categories,
      builder: (context, categoriesSnapshot) =>
          _buildPage(categoriesSnapshot.data?.all ?? const []),
    );
  }

  Widget _buildPage(List<String> categories) {
    return StreamBuilder<List<ItemData>>(
      stream: _items,
      builder: (context, snapshot) {
        final allItems = snapshot.data ?? const <ItemData>[];
        // Functional items first, then by name.
        final listed = allItems.where(_isListed).toList()
          ..sort(
            (a, b) => a.damage != b.damage
                ? a.damage.compareTo(b.damage)
                : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        final total = listed.fold(0, (sum, item) => sum + _amountOf(item));
        final allSelected =
            listed.isNotEmpty &&
            listed.every((item) => _amountOf(item) == item.quantity);
        final isPersonal = widget.borrower == personal;
        final colors = Theme.of(context).colorScheme;
        // One tab per category; when returning, only those with borrowed items.
        final tabs = widget.returning
            ? categories.where((tab) => _inTab(listed, tab).isNotEmpty).toList()
            : categories;
        return DefaultTabController(
          // A new controller whenever the shown tabs change.
          key: ValueKey(tabs.join('/')),
          length: tabs.length,
          child: Scaffold(
            appBar: AppBar(
              title: Text(switch ((widget.returning, isPersonal)) {
                (true, true) => 'Persönliches zurückgeben',
                (true, false) => 'Von ${widget.borrower} zurückgeben',
                (false, true) => 'Persönlich ausleihen',
                (false, false) => 'An ${widget.borrower} ausleihen',
              }),
              // Scrollable tabs, one per category.
              bottom: tabs.isEmpty
                  ? null
                  : TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [
                        for (final tab in tabs) Tab(height: 36, text: tab),
                      ],
                      labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      labelColor: colors.onPrimary,
                      unselectedLabelColor: colors.onPrimary.withValues(
                        alpha: 0.7,
                      ),
                      indicatorColor: colors.onPrimary,
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerHeight: 0,
                    ),
            ),
            body: switch (snapshot) {
              AsyncSnapshot(hasError: true) => EmptyState(
                icon: Icons.error_outline,
                text: 'Fehler: ${snapshot.error}',
              ),
              AsyncSnapshot(hasData: false) => const Center(
                child: CircularProgressIndicator(),
              ),
              _ when listed.isEmpty => EmptyState(
                icon: Icons.inventory_2_outlined,
                text: widget.returning
                    ? '${widget.borrower} hat gerade kein Material'
                    : 'Gerade ist kein Material verfügbar',
              ),
              _ => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Select everything at once, then untick what stays.
                  if (widget.returning)
                    CheckboxListTile(
                      tristate: true,
                      value: allSelected ? true : (total > 0 ? null : false),
                      onChanged: (_) => setState(() {
                        for (final item in listed) {
                          _amounts[_key(item)] = allSelected
                              ? 0
                              : item.quantity;
                        }
                      }),
                      title: const Text('Alle auswählen'),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: spacing,
                      ),
                    ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        for (final tab in tabs) _buildList(_inTab(listed, tab)),
                      ],
                    ),
                  ),
                ],
              ),
            },
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  spacing,
                  8,
                  spacing,
                  spacing,
                ),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: total == 0 || _saving
                      ? null
                      : () => _submit(allItems, listed),
                  icon: Icon(
                    widget.returning
                        ? Icons.assignment_return_outlined
                        : Icons.shopping_basket_outlined,
                  ),
                  label: Text(
                    total == 0
                        ? 'Material auswählen'
                        : widget.returning
                        ? '${itemCount(total)} zurückgeben'
                        : '${itemCount(total)} '
                              '${checkoutTarget(widget.borrower)} ausleihen',
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static List<ItemData> _inTab(List<ItemData> items, String tab) =>
      items.where((item) => item.category == tab).toList();

  Widget _buildList(List<ItemData> items) {
    if (items.isEmpty) {
      return EmptyState(
        icon: Icons.inventory_2_outlined,
        text: widget.returning
            ? 'Hier hat ${widget.borrower} nichts ausgeliehen'
            : 'Hier ist gerade nichts verfügbar',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(spacing),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        return Card(
          color: DamageIcon.backgroundFor(item.damage),
          child: TransferTile(
            item: item,
            countLabel: widget.returning ? 'ausgeliehen' : 'verfügbar',
            amount: _amountOf(item),
            onChanged: (amount) => _setAmount(item, amount),
          ),
        );
      },
    );
  }
}

/// One item in the checkout or return list: a checkbox for single items,
/// a minus/plus counter for items with a quantity.
class TransferTile extends StatelessWidget {
  const TransferTile({
    super.key,
    required this.item,
    required this.countLabel,
    required this.amount,
    required this.onChanged,
  });

  final ItemData item;

  /// Shown after the quantity, e.g. "verfügbar" or "ausgeliehen".
  final String countLabel;
  final int amount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final single = item.quantity == 1;
    return ListTile(
      leading: DamageIcon(damage: item.damage),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.location.isNotEmpty) LocationText(location: item.location),
          // Unlimited items have no count worth showing.
          if (!single && !item.unlimited) Text('${item.quantity} $countLabel'),
          if (item.damage > 0)
            Text(
              '${damageLabels[item.damage]}: ${item.damageDescription}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: DamageIcon.colorFor(item.damage)),
            ),
        ],
      ),
      onTap: single ? () => onChanged(amount == 1 ? 0 : 1) : null,
      trailing: single
          ? Checkbox(
              value: amount == 1,
              onChanged: (checked) => onChanged(checked! ? 1 : 0),
            )
          : QuantityStepper(
              value: amount,
              max: item.unlimited ? null : item.quantity,
              onChanged: onChanged,
            ),
    );
  }
}

/// Minus/plus counter for a number between [min] and [max], without upper
/// limit when [max] is null.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.max,
    required this.onChanged,
    this.min = 0,
  });

  final int value;
  final int min;
  final int? max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Weniger',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'Mehr',
          onPressed: max == null || value < max!
              ? () => onChanged(value + 1)
              : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

/// [date] as DD.MM, e.g. 07.03.
String dayMonth(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}.'
    '${date.month.toString().padLeft(2, '0')}';

/// "1 Gegenstand" or "N Gegenstände".
String itemCount(int count) =>
    count == 1 ? '1 Gegenstand' : '$count Gegenstände';

/// Who material is checked out to, as used in "… an CaEx ausleihen" or
/// "… persönlich ausleihen".
String checkoutTarget(String borrower) =>
    borrower == personal ? 'persönlich' : 'an $borrower';

/// Tag of a selected age group or Persönlich, filled with its color, with a
/// small x to remove it.
class BorrowerChip extends StatelessWidget {
  const BorrowerChip({
    super.key,
    required this.borrower,
    required this.onDeleted,
  });

  final String borrower;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    final color = StatusTag.colors[borrower] ?? Colors.grey;
    final textColor = StatusTag.textColorOn(color);
    return InputChip(
      label: Text(borrower),
      labelStyle: TextStyle(
        color: textColor,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      // Small pill shape.
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      labelPadding: const EdgeInsets.only(left: 6),
      backgroundColor: color,
      side: BorderSide.none,
      deleteIcon: const Icon(Icons.close, size: 14),
      deleteIconColor: textColor,
      deleteButtonTooltipMessage: '$borrower entfernen',
      onDeleted: onDeleted,
    );
  }
}

/// Small circle in an age group's color.
class AgeGroupDot extends StatelessWidget {
  const AgeGroupDot({super.key, required this.ageGroup});

  final String ageGroup;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: StatusTag.colors[ageGroup],
        shape: BoxShape.circle,
      ),
    );
  }
}

/// All items with one of [statuses] in one list, grouped under collapsible
/// headers per category. Categories without such items are left out.
class _AgeGroupList extends StatefulWidget {
  const _AgeGroupList({required this.categories, required this.statuses});

  final Categories categories;
  final Set<String> statuses;

  @override
  State<_AgeGroupList> createState() => _AgeGroupListState();
}

class _AgeGroupListState extends State<_AgeGroupList> {
  late Stream<Map<String, List<ItemData>>> _items;

  @override
  void initState() {
    super.initState();
    _items = Firestore().watchItemsOfCategories(widget.categories.all);
  }

  @override
  void didUpdateWidget(_AgeGroupList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only resubscribe when the categories changed, not on every rebuild.
    if (!listEquals(oldWidget.categories.all, widget.categories.all)) {
      _items = Firestore().watchItemsOfCategories(widget.categories.all);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, List<ItemData>>>(
      stream: _items,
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
        // Items per category in category order, each sorted by name.
        final groups = {
          for (final category in widget.categories.all)
            category: snapshot.data![category]!
                .where((item) => widget.statuses.contains(item.status))
                .toList(),
        }..removeWhere((category, items) => items.isEmpty);
        if (groups.isEmpty) {
          return const EmptyState(
            icon: Icons.groups_outlined,
            text: 'Die ausgewählten Stufen haben gerade kein Material',
          );
        }
        return ListView(
          // Bottom padding keeps the last item clear of the buttons.
          padding: const EdgeInsets.fromLTRB(spacing, 8, spacing, spacing + 80),
          children: [
            for (final MapEntry(key: category, value: items) in groups.entries)
              _CategorySection(category: category, items: items),
          ],
        );
      },
    );
  }
}

/// Collapsible header of one category with its items below.
class _CategorySection extends StatelessWidget {
  const _CategorySection({required this.category, required this.items});

  final String category;
  final List<ItemData> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pieces = items.fold(0, (sum, item) => sum + item.countedQuantity);
    return ExpansionTile(
      // Remembers whether it is collapsed while scrolling.
      key: PageStorageKey(category),
      initiallyExpanded: true,
      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: Icon(
        CategoryCard.icons[category] ?? Icons.inventory_2_outlined,
        color: theme.colorScheme.primary,
      ),
      title: Text(category, style: theme.textTheme.titleMedium),
      subtitle: Text(itemCount(pieces)),
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              color: DamageIcon.backgroundFor(item.damage),
              child: ItemTile(item: item),
            ),
          ),
      ],
    );
  }
}

/// Grid of category cards, two columns on phones and more on wider screens.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({super.key, required this.categories});

  final Categories categories;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      // Bottom padding keeps the last row clear of a floating button.
      padding: const EdgeInsets.fromLTRB(
        spacing,
        spacing,
        spacing,
        spacing + 80,
      ),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisExtent: 116,
        crossAxisSpacing: spacing,
        mainAxisSpacing: spacing,
      ),
      itemCount: categories.all.length,
      itemBuilder: (context, index) =>
          CategoryCard(category: categories.all[index], categories: categories),
    );
  }
}

/// Runs a Firestore action and shows a German error message if it fails.
/// Returns whether the action succeeded.
Future<bool> runWithErrorMessage(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Fehler: $e')));
    return false;
  }
}

/// Card for one category showing its icon, name and item count.
/// Tapping opens the category's items; the menu edits or deletes it.
/// Essential categories are marked with a lock. Only material admins can
/// edit or delete categories, and only admins protected ones, so only they
/// get the menu.
class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.category,
    required this.categories,
  });

  final String category;
  final Categories categories;

  /// Icons for the default categories, custom ones get a generic box.
  static const Map<String, IconData> icons = {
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
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      icons[category] ?? Icons.inventory_2_outlined,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const Spacer(),
                  if (_canEdit(context)) _menu(context),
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
                        final items = snapshot.data ?? const [];
                        // Pieces per damage state, shown next to its icon.
                        int countOf(int damage) => items
                            .where((item) => item.damage == damage)
                            .fold(0, (sum, item) => sum + item.countedQuantity);
                        // Shrinks instead of overflowing on large counts.
                        return FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              for (final damage in damageLabels.keys) ...[
                                Tooltip(
                                  message: damageLabels[damage]!,
                                  child: DamageIcon(damage: damage, size: 16),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${countOf(damage)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  if (essential)
                    Padding(
                      // Centers the lock under the menu button above it.
                      padding: const EdgeInsets.only(right: 12),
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

  bool _canEdit(BuildContext context) {
    final user = UserScope.of(context);
    return categories.isEssential(category)
        ? user.isAdmin
        : user.isMaterialAdmin;
  }

  Widget _menu(BuildContext context) {
    return PopupMenuButton<_CategoryAction>(
      tooltip: 'Optionen',
      // Compact, as tall as the category icon next to it.
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(40),
        minimumSize: const Size.square(40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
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
    this.action = 'Löschen',
  });

  final String title;
  final String text;

  /// Label of the confirming button.
  final String action;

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
          child: Text(action),
        ),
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

/// Full screen list of the items in one category.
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
            itemBuilder: (context, index) => Card(
              color: DamageIcon.backgroundFor(items[index].damage),
              child: ItemTile(item: items[index]),
            ),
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
/// as tents always get quantity 1, all others ask for it or are unlimited.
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
    text: _unlimited ? null : widget.item?.quantity.toString(),
  );

  /// Consumables and items with many pieces are unlimited (quantity 0).
  late bool _unlimited = widget.item?.unlimited ?? false;
  late final TextEditingController _location = TextEditingController(
    text: widget.item?.location,
  );
  String? _nameError;
  String? _quantityError;
  String? _locationError;

  bool get _askQuantity => !singleItemCategories.contains(widget.category);

  /// Regular users can only change the description of an existing item;
  /// material admins can change everything.
  bool get _onlyDescription =>
      widget.item != null && !UserScope.of(context).isMaterialAdmin;

  /// Only available entries can be unlimited; checked out pieces always
  /// have a fixed number.
  bool get _offerUnlimited =>
      _askQuantity &&
      (widget.item?.status ?? itemStatuses.first) == itemStatuses.first;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _quantity.dispose();
    _location.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final quantity = _unlimited
        ? 0
        : _askQuantity
        ? int.tryParse(_quantity.text)
        : 1;
    final location = _location.text.trim();
    setState(() {
      _locationError = location.isEmpty
          ? 'Bitte einen Lagerort eingeben'
          : null;
      _nameError = name.isEmpty ? 'Bitte einen Namen eingeben' : null;
      _quantityError = !_unlimited && (quantity == null || quantity < 1)
          ? 'Bitte eine Anzahl von mindestens 1 eingeben'
          : null;
    });
    if (_nameError != null ||
        _quantityError != null ||
        _locationError != null) {
      return;
    }
    final item = widget.item;
    Navigator.of(context).pop(
      ItemData(
        id: item?.id ?? '',
        name: name,
        category: widget.category,
        description: _description.text.trim(),
        location: location,
        quantity: quantity!,
        status: item?.status ?? itemStatuses.first,
        borrowerName: item?.borrowerName ?? '',
        borrowedOn: item?.borrowedOn,
        damage: item?.damage ?? 0,
        damageDescription: item?.damageDescription ?? '',
        damageReporter: item?.damageReporter ?? '',
        damageReportedOn: item?.damageReportedOn,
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
              enabled: !_onlyDescription,
              autofocus: !_onlyDescription,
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
                enabled: !_unlimited && !_onlyDescription,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Anzahl',
                  hintText: _unlimited ? 'unbegrenzt' : null,
                  errorText: _unlimited ? null : _quantityError,
                ),
              ),
            ],
            if (_offerUnlimited)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _unlimited,
                onChanged: _onlyDescription
                    ? null
                    : (value) => setState(() => _unlimited = value),
                title: const Text('Unbegrenzt'),
                subtitle: const Text('Verbrauchsmaterial oder sehr viele'),
              ),
            const SizedBox(height: spacing),
            TextField(
              controller: _location,
              enabled: !_onlyDescription,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Lagerort',
                hintText: 'z. B. Materialraum, Regal 2',
                prefixIcon: const Icon(Icons.place_outlined),
                errorText: _locationError,
              ),
            ),
            const SizedBox(height: spacing),
            TextField(
              controller: _description,
              autofocus: _onlyDescription,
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

/// Where an item is stored, with a small pin in front, optionally after
/// its category.
class LocationText extends StatelessWidget {
  const LocationText({
    super.key,
    required this.location,
    this.category,
    this.maxLines = 1,
  });

  final String location;

  /// Named in front of the location, as in "Zelte · 📍 Materialraum".
  final String? category;

  /// Cut off after this many lines; null shows everything.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    // Inline icon, so the text wraps around nothing and never overflows.
    return Text.rich(
      TextSpan(
        children: [
          if (category != null) TextSpan(text: '$category · '),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                Icons.place_outlined,
                size: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextSpan(text: location),
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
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

/// One item with its details and actions. Long texts are cut off; tapping
/// the item shows them in full, tapping again collapses it.
class ItemTile extends StatefulWidget {
  const ItemTile({super.key, required this.item, this.overview = false});

  final ItemData item;

  /// In the damage overview the category is named and buttons below the
  /// tile change the damage report and, for material admins, remove it
  /// (Behoben) or delete the item (Aussortieren).
  final bool overview;

  @override
  State<ItemTile> createState() => _ItemTileState();
}

class _ItemTileState extends State<ItemTile> {
  bool _expanded = false;

  ItemData get item => widget.item;
  bool get overview => widget.overview;

  /// Line limit for a text, none while expanded.
  int? _lines(int collapsed) => _expanded ? null : collapsed;

  TextOverflow? get _overflow => _expanded ? null : TextOverflow.ellipsis;

  @override
  Widget build(BuildContext context) {
    final tile = _buildTile(context);
    if (!overview) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          // One row of equally wide, compact buttons on every screen size.
          child: Row(
            children: [
              _quickAction(
                icon: Icons.edit_note,
                label: 'Ändern',
                onPressed: () => _editReport(context),
              ),
              if (UserScope.of(context).isMaterialAdmin) ...[
                _quickAction(
                  icon: Icons.healing_outlined,
                  label: 'Behoben',
                  onPressed: () => _deleteReport(context),
                ),
                _quickAction(
                  icon: Icons.delete_outline,
                  label: 'Aussortieren',
                  color: Theme.of(context).colorScheme.error,
                  onPressed: () => _delete(context),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Small button of the damage overview; its text shrinks rather than
  /// wrapping on narrow screens.
  Widget _quickAction({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Color? color,
  }) {
    return Expanded(
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: color,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          iconSize: 18,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        onPressed: onPressed,
        icon: Icon(icon),
        label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
      ),
    );
  }

  Widget _buildTile(BuildContext context) {
    return ListTile(
      onTap: () => setState(() => _expanded = !_expanded),
      leading: DamageIcon(damage: item.damage),
      // Long names and descriptions are cut off so narrow screens stay tidy.
      title: Text(
        // Unlimited items (quantity 0) show just their name, like single ones.
        item.quantity > 1 ? '${item.quantity}x ${item.name}' : item.name,
        maxLines: _lines(1),
        overflow: _overflow,
      ),
      subtitle:
          item.description.isEmpty &&
              item.location.isEmpty &&
              item.damage == 0 &&
              !overview
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The damage overview names the category next to the
                // location and leaves out the description.
                if (overview && item.location.isEmpty) Text(item.category),
                if (item.location.isNotEmpty)
                  LocationText(
                    location: item.location,
                    category: overview ? item.category : null,
                    maxLines: _lines(1),
                  ),
                if (item.description.isNotEmpty && !overview)
                  Text(
                    item.description,
                    maxLines: _lines(2),
                    overflow: _overflow,
                  ),
                if (item.damage > 0)
                  Text(
                    '${damageLabels[item.damage]}: ${item.damageDescription}',
                    maxLines: _lines(2),
                    overflow: _overflow,
                    style: TextStyle(
                      color: DamageIcon.colorFor(item.damage),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                if (item.damage > 0 && item.damageReporter.isNotEmpty)
                  Text(
                    [
                      'Gemeldet von ${shortName(item.damageReporter)}',
                      if (item.damageReportedOn case final date?)
                        'am ${dayMonth(date)}',
                    ].join(' '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
      // The damage overview has its own buttons below the tile instead of
      // the menu, and only names the status when the item is not available.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!overview || item.status != itemStatuses.first)
            StatusTag(
              status: item.status,
              label: [
                item.statusLabel,
                if (item.borrowedOn case final date?) dayMonth(date),
              ].join(' · '),
            ),
          if (!overview)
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
                // Only material admins remove damage reports.
                if (item.damage > 0 && UserScope.of(context).isMaterialAdmin)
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
                if (UserScope.of(context).isMaterialAdmin)
                  const PopupMenuItem(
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
      // From the damage overview, deleting means sorting out broken items.
      builder: (context) => overview
          ? ConfirmDeleteDialog(
              title: 'Gegenstand aussortieren?',
              text: '„${item.name}“ wird aus dem Inventar entfernt.',
              action: 'Aussortieren',
            )
          : ConfirmDeleteDialog(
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
      () => Firestore().setDamageReport(
        item,
        report.damage,
        report.description,
        affected: report.affected,
        reporter: currentUserName(),
      ),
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

/// A damage report as entered in [DamageReportDialog], with how many pieces
/// of the item it affects.
typedef DamageReport = ({int damage, String description, int affected});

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

  /// How many pieces the report affects. Only asked for a new report on an
  /// item with several pieces; an existing report covers its whole entry.
  late int _affected = _askAffected ? 1 : widget.item.quantity;

  bool get _askAffected => widget.item.damage == 0 && widget.item.quantity > 1;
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
    Navigator.of(context).pop<DamageReport>((
      damage: _damage,
      description: description,
      affected: _affected,
    ));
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
            if (_askAffected) ...[
              const SizedBox(height: spacing),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Wie viele sind betroffen? '
                      '(von ${widget.item.quantity})',
                    ),
                  ),
                  QuantityStepper(
                    value: _affected,
                    min: 1,
                    max: widget.item.quantity,
                    onChanged: (value) => setState(() => _affected = value),
                  ),
                ],
              ),
            ],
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
  const DamageIcon({super.key, required this.damage, this.size});

  final int damage;
  final double? size;

  /// Color of a damage state, also used for the damage report text.
  /// Background tint of an item card in a damage state, or null for the
  /// default card color when the item is functional.
  static Color? backgroundFor(int damage) => switch (damage) {
    1 => Colors.orange.shade50,
    2 => Colors.red.shade50,
    _ => null,
  };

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
    return Icon(icon, color: colorFor(damage), size: size);
  }
}

/// Small colored label showing the item's status, colored by [status]
/// and saying [label], e.g. who has a personal item.
class StatusTag extends StatelessWidget {
  const StatusTag({super.key, required this.status, String? label})
    : label = label ?? status;

  final String status;
  final String label;

  /// Dark text on light colors for readability, white on dark ones.
  static Color textColorOn(Color color) =>
      color.computeLuminance() > 0.4 ? Colors.black87 : Colors.white;

  /// Muted colors per status, used for tags, dots and chips.
  static const Map<String, Color> colors = {
    'Verfügbar': Color(0xFF8A8F8C),
    'Persönlich': Color(0xFF8E6BAE),
    'Bieber': Color(0xFF8D6E63),
    'WiWö': Color(0xFFE3C15A),
    'GuSp': Color(0xFF5E9E6E),
    'CaEx': Color(0xFF5B8DB8),
    'RaRo': Color(0xFFC8615A),
  };

  @override
  Widget build(BuildContext context) {
    final color = colors[status] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: textColorOn(color),
        ),
      ),
    );
  }
}
