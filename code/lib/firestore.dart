import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// The five age groups that can check out material.
const List<String> ageGroups = ['Bieber', 'WiWö', 'GuSp', 'CaEx', 'RaRo'];

/// Status of items checked out for personal use by one person.
const String personal = 'Persönlich';

/// Everyone who can check out material: for personal use or an age group.
/// These are the options wherever a Stufe is chosen.
const List<String> borrowers = [personal, ...ageGroups];

/// All states an item can be in.
const List<String> itemStatuses = ['Verfügbar', ...borrowers];

/// Damage states: no report means 0, a report sets 1 or 2.
const Map<int, String> damageLabels = {
  0: 'Funktionsfähig',
  1: 'Beschädigt',
  2: 'Defekt',
};

/// Categories whose items are single pieces, so their quantity is always 1.
const List<String> singleItemCategories = [
  'Zelte',
  'Überzelte',
  'Zwischenzelte',
];

/// Categories that exist by default and are protected by the admin password.
const List<String> defaultCategories = [
  'Zelte',
  'Überzelte',
  'Zwischenzelte',
  'Zeltzubehör',
  'Kochutensilien',
  'Hygienematerial',
  'Werkzeuge',
  'Sonstiges',
];

/// Domain every member's email address belongs to.
const String emailDomain = '@gruppe81.at';

/// Permission every newly registered user gets.
const String defaultPermission = 'Standard';

/// Permission for the material admin rights, see [UserData.isMaterialAdmin].
const String materialteamPermission = 'Materialteam';

/// Permission for the material admin rights and managing users.
const String adminPermission = 'Admin';

/// All roles a user can have, from the fewest rights to the most.
const List<String> permissions = [
  defaultPermission,
  materialteamPermission,
  adminPermission,
];

/// Whether [localPart] (the email before [emailDomain]) has the form
/// firstname.surname, with hyphens allowed in double names.
bool isValidEmailLocalPart(String localPart) =>
    RegExp(r'^[a-z]+(-[a-z]+)*\.[a-z]+(-[a-z]+)*$')
        .hasMatch(localPart.toLowerCase());

/// "Anna-Lena Muster" shortened to "Anna-Lena M.".
String shortName(String name) {
  final parts = name.split(' ');
  if (parts.length < 2) return name;
  return '${parts.sublist(0, parts.length - 1).join(' ')} '
      '${parts.last[0]}.';
}

/// The user's name taken from their firstname.surname email address,
/// e.g. "anna-lena.muster@gruppe81.at" becomes "Anna-Lena Muster".
String nameFromEmail(String email) {
  String capitalize(String word) =>
      word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);
  return email
      .split('@')
      .first
      .toLowerCase()
      .split('.')
      .map((part) => part.split('-').map(capitalize).join('-'))
      .join(' ');
}

class Firestore {
  Firestore._();

  static final Firestore _instance = Firestore._();

  factory Firestore() {
    return _instance;
  }

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Document storing the `categories` array and the protected `essentials` array.
  DocumentReference<Map<String, dynamic>> get _categoriesDoc =>
      _db.collection('categories').doc('categories');

  /// Creates the categories document with the default categories if it does not exist yet.
  Future<void> ensureCategories() async {
    final snapshot = await _categoriesDoc.get();
    if (!snapshot.exists) {
      await _categoriesDoc.set({
        'categories': defaultCategories,
        'essentials': defaultCategories,
      });
    }
  }

  /// Registers a verified user in the users collection on their first login,
  /// with the name taken from their email, the default permission and no
  /// age groups yet.
  Future<void> ensureUser(String uid, String email) async {
    final doc = _db.collection('users').doc(uid);
    if (!(await doc.get()).exists) {
      await doc.set({
        'email': email,
        'name': nameFromEmail(email),
        'permission': defaultPermission,
        'ageGroups': <String>[],
      });
    }
  }

  /// Live data of the given user.
  Stream<UserData> watchUser(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((snapshot) => UserData.fromMap(uid, snapshot.data() ?? const {}));
  }

  /// Live list of all users, sorted by name.
  Stream<List<UserData>> watchUsers() {
    return _db
        .collection('users')
        .orderBy('name')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => UserData.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  /// Sets a user's permission and age groups; only admins may do this.
  Future<void> setUserRole(
    String uid,
    String permission,
    List<String> ageGroups,
  ) {
    return _db.collection('users').doc(uid).update({
      'permission': permission,
      'ageGroups': ageGroups,
    });
  }

  /// Live list of all categories together with the protected essentials.
  Stream<Categories> watchCategories() {
    return _categoriesDoc.snapshots().map(
      (snapshot) => Categories(
        all: List<String>.from(snapshot.data()?['categories'] ?? const []),
        essentials: List<String>.from(
          snapshot.data()?['essentials'] ?? const [],
        ),
      ),
    );
  }

  Future<void> addCategory(String name) {
    return _categoriesDoc.update({
      'categories': FieldValue.arrayUnion([name]),
    });
  }

  /// Renames a category and moves all of its items into the new collection.
  /// Everything happens in one batch so the data never ends up half moved.
  Future<void> renameCategory(String oldName, String newName) async {
    final data = (await _categoriesDoc.get()).data()!;
    final categories = List<String>.from(data['categories']);
    final essentials = List<String>.from(data['essentials'] ?? const []);
    final items = await _db.collection(oldName).get();
    final batch = _db.batch();
    for (final doc in items.docs) {
      batch.set(_db.collection(newName).doc(doc.id), doc.data());
      batch.delete(doc.reference);
    }
    // Keep the category at its position in the list.
    categories[categories.indexOf(oldName)] = newName;
    // An essential category stays essential under its new name.
    final essentialIndex = essentials.indexOf(oldName);
    if (essentialIndex != -1) essentials[essentialIndex] = newName;
    batch.update(_categoriesDoc, {
      'categories': categories,
      'essentials': essentials,
    });
    await batch.commit();
  }

  /// Deletes a category together with all of its items.
  Future<void> deleteCategory(String name) async {
    final items = await _db.collection(name).get();
    final batch = _db.batch();
    for (final doc in items.docs) {
      batch.delete(doc.reference);
    }
    batch.update(_categoriesDoc, {
      'categories': FieldValue.arrayRemove([name]),
      'essentials': FieldValue.arrayRemove([name]),
    });
    await batch.commit();
  }

  /// Live list of all items in the given category, sorted by name.
  Stream<List<ItemData>> watchItems(String category) {
    return _db
        .collection(category)
        .orderBy('name')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => ItemData.fromMap(doc.id, category, doc.data()))
              .toList(),
        );
  }

  /// Live items of several categories at once, keyed by category.
  /// Emits once every category delivered its first snapshot, then on
  /// every change in any of them.
  Stream<Map<String, List<ItemData>>> watchItemsOfCategories(
    List<String> categories,
  ) {
    final latest = <String, List<ItemData>>{};
    final subscriptions = <StreamSubscription<List<ItemData>>>[];
    late final StreamController<Map<String, List<ItemData>>> controller;
    controller = StreamController(
      onListen: () {
        if (categories.isEmpty) controller.add({});
        for (final category in categories) {
          subscriptions.add(
            watchItems(category).listen((items) {
              latest[category] = items;
              if (latest.length == categories.length) {
                controller.add(Map.of(latest));
              }
            }, onError: controller.addError),
          );
        }
      },
      onCancel: () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream;
  }

  /// Live list of all items of all categories, following category changes.
  Stream<List<ItemData>> watchAllItems() {
    StreamSubscription<Categories>? categoriesSubscription;
    StreamSubscription<Map<String, List<ItemData>>>? itemsSubscription;
    late final StreamController<List<ItemData>> controller;
    controller = StreamController(
      onListen: () {
        categoriesSubscription = watchCategories().listen((categories) {
          // Switch to the items of the new category list.
          itemsSubscription?.cancel();
          itemsSubscription = watchItemsOfCategories(categories.all).listen(
            (byCategory) => controller.add([
              for (final category in categories.all) ...byCategory[category]!,
            ]),
            onError: controller.addError,
          );
        }, onError: controller.addError);
      },
      onCancel: () async {
        await itemsSubscription?.cancel();
        await categoriesSubscription?.cancel();
      },
    );
    return controller.stream;
  }

  /// Applies [changes] (new status or damage fields) to [amount] pieces of
  /// [item] within [batch], or to the whole entry when [amount] is null or
  /// covers all of it. The whole entry changes itself, part of it is split
  /// off into a second entry. If [target] already holds the changed state,
  /// the pieces are added to it instead, so the same item never appears
  /// twice in the same state.
  ///
  /// Unlimited entries ([ItemData.unlimited]) never run out: taking pieces
  /// from one leaves it as it is, and pieces added to one simply disappear
  /// in it.
  ///
  /// Returns the entry that holds the changed state if this created it,
  /// so later moves in the same batch can merge into it.
  ItemData? _moveAmount(
    WriteBatch batch,
    ItemData item,
    int? amount,
    Map<String, dynamic> changes,
    ItemData? target,
  ) {
    final collection = _db.collection(item.category);
    final source = collection.doc(item.id);
    ItemData changedEntry(String id, int quantity) => ItemData.fromMap(
      id,
      item.category,
      {...item.toMap(), ...changes, 'quantity': quantity},
    );
    final whole =
        amount == null || (!item.unlimited && amount >= item.quantity);
    if (whole) {
      if (target == null) {
        batch.update(source, changes);
        return changedEntry(item.id, item.quantity);
      }
      if (item.unlimited && !target.unlimited) {
        batch.update(collection.doc(target.id), {'quantity': 0});
      } else if (!target.unlimited) {
        batch.update(collection.doc(target.id), {
          'quantity': FieldValue.increment(item.quantity),
        });
      }
      batch.delete(source);
      return null;
    }
    if (!item.unlimited) {
      batch.update(source, {'quantity': FieldValue.increment(-amount)});
    }
    if (target == null) {
      final created = collection.doc();
      batch.set(created, {...item.toMap(), ...changes, 'quantity': amount});
      return changedEntry(created.id, amount);
    }
    if (!target.unlimited) {
      batch.update(collection.doc(target.id), {
        'quantity': FieldValue.increment(amount),
      });
    }
    return null;
  }

  /// Gives the given amount of each item the new [status] and
  /// [borrowerName] in one batch, checked out today or, when made available
  /// again, without a date. Splitting and merging entries as described in [_moveAmount]. Entries
  /// created along the way are merge targets too, so moving several entries
  /// of the same item ends up in one entry. [allItems] are the current items
  /// used to find entries to merge into.
  Future<void> _changeStatus(
    Map<ItemData, int> amounts,
    String status,
    String borrowerName,
    List<ItemData> allItems,
  ) {
    final now = DateTime.now();
    final borrowedOn = status == itemStatuses.first
        ? null
        : DateTime(now.year, now.month, now.day);
    final batch = _db.batch();
    final known = [...allItems];
    amounts.forEach((item, amount) {
      final target = known
          .where(
            (other) =>
                other.id != item.id &&
                other.status == status &&
                other.borrowerName == borrowerName &&
                other.borrowedOn == borrowedOn &&
                other.isSameKindAs(item),
          )
          .firstOrNull;
      final created = _moveAmount(batch, item, amount, {
        'status': status,
        'borrowerName': borrowerName,
        'borrowedOn': borrowedOn == null
            ? null
            : Timestamp.fromDate(borrowedOn),
      }, target);
      if (created != null) known.add(created);
    });
    return batch.commit();
  }

  /// Checks out the given amount of each item to [borrower]; personal
  /// checkouts remember [userName] as the one who has them.
  Future<void> checkOut(
    Map<ItemData, int> amounts,
    String borrower,
    String userName,
    List<ItemData> allItems,
  ) => _changeStatus(
    amounts,
    borrower,
    borrower == personal ? userName : '',
    allItems,
  );

  /// Returns the given amount of each item, making it available again and
  /// merging it back into the available entry of the same item.
  Future<void> returnItems(
    Map<ItemData, int> amounts,
    List<ItemData> allItems,
  ) => _changeStatus(amounts, itemStatuses.first, '', allItems);

  /// Returns every checked out item of every borrower at once.
  Future<void> returnAll() async {
    final categories = List<String>.from(
      (await _categoriesDoc.get()).data()?['categories'] ?? const [],
    );
    final allItems = [
      for (final category in categories)
        for (final doc in (await _db.collection(category).get()).docs)
          ItemData.fromMap(doc.id, category, doc.data()),
    ];
    await returnItems({
      for (final item in allItems)
        if (item.status != itemStatuses.first) item: item.quantity,
    }, allItems);
  }

  Future<void> addItem(ItemData item) {
    return _db.collection(item.category).add(item.toMap());
  }

  Future<void> updateItem(ItemData item) {
    return _db.collection(item.category).doc(item.id).update(item.toMap());
  }

  Future<void> deleteItem(ItemData item) {
    return _db.collection(item.category).doc(item.id).delete();
  }

  /// Writes, edits or (with damage 0 and an empty description) removes the
  /// damage report of [affected] pieces of an item, all of them by default
  /// and always for an unlimited item.
  /// Affected pieces are split off into their own entry, and merged into an
  /// entry that already has exactly this report and status, as described in
  /// [_moveAmount]. Removing a report merges the pieces back that way too.
  /// A new report remembers [reporter] and today as who wrote it and when;
  /// editing a report keeps those of whoever wrote it first.
  Future<void> setDamageReport(
    ItemData item,
    int damage,
    String description, {
    int? affected,
    String reporter = '',
  }) async {
    final now = DateTime.now();
    final keep = item.damage > 0 && item.damageReporter.isNotEmpty;
    final reportedOn = damage == 0
        ? null
        : keep
        ? item.damageReportedOn
        : DateTime(now.year, now.month, now.day);
    final changes = {
      'damage': damage,
      'damageDescription': description,
      'damageReporter': damage == 0
          ? ''
          : keep
          ? item.damageReporter
          : reporter,
      'damageReportedOn': reportedOn == null
          ? null
          : Timestamp.fromDate(reportedOn),
    };
    final changed = ItemData.fromMap(item.id, item.category, {
      ...item.toMap(),
      ...changes,
    });
    final others = await _db.collection(item.category).get();
    final target = others.docs
        .map((doc) => ItemData.fromMap(doc.id, item.category, doc.data()))
        .where(
          (other) =>
              other.id != item.id &&
              other.status == item.status &&
              other.borrowerName == item.borrowerName &&
              other.borrowedOn == item.borrowedOn &&
              other.isSameKindAs(changed),
        )
        .firstOrNull;
    final batch = _db.batch();
    _moveAmount(batch, item, item.unlimited ? null : affected, changes, target);
    await batch.commit();
  }
}

class UserData {
  const UserData({
    required this.id,
    required this.email,
    required this.name,
    required this.permission,
    required this.ageGroups,
  });

  final String id;
  final String email;
  final String name;
  final String permission;

  /// The age groups the user belongs to, assigned by admins.
  final List<String> ageGroups;

  /// Admins can manage users, besides being material admins.
  bool get isAdmin => permission == adminPermission;

  /// Material admins (admins and the Materialteam) can edit and delete
  /// protected categories, return everything at once and check out for
  /// every age group.
  bool get isMaterialAdmin => isAdmin || permission == materialteamPermission;

  /// Who this user may check out material for: material admins for everyone,
  /// others only for themselves and their own age groups.
  List<String> get allowedBorrowers =>
      isMaterialAdmin ? borrowers : borrowers.where(_mayBorrowFor).toList();

  /// This user with another permission, as when an admin views the app as
  /// another role.
  UserData withPermission(String permission) => UserData(
    id: id,
    email: email,
    name: name,
    permission: permission,
    ageGroups: ageGroups,
  );

  bool _mayBorrowFor(String borrower) =>
      borrower == personal || ageGroups.contains(borrower);

  factory UserData.fromMap(String id, Map<String, dynamic> data) {
    return UserData(
      id: id,
      email: data['email'] ?? '',
      name: data['name'] ?? '',
      permission: data['permission'] ?? defaultPermission,
      ageGroups: List<String>.from(data['ageGroups'] ?? const []),
    );
  }
}

class Categories {
  const Categories({required this.all, required this.essentials});

  final List<String> all;
  final List<String> essentials;

  bool isEssential(String category) => essentials.contains(category);
}

class ItemData {
  String id;
  String name;
  String category;
  String description;

  /// Where the item is stored.
  String location;
  String status;

  /// Name of the person who has the item, only set when [status] is
  /// [personal].
  String borrowerName;

  /// Day the item was checked out, null while it is available.
  DateTime? borrowedOn;
  int damage;
  String damageDescription;

  /// Name of who wrote the damage report and the day they wrote it; empty
  /// and null without a report.
  String damageReporter;
  DateTime? damageReportedOn;

  /// Number of pieces; 0 means unlimited, see [unlimited].
  int quantity;

  ItemData({
    this.id = '',
    required this.name,
    this.quantity = 1,
    required this.category,
    required this.description,
    required this.location,
    required this.status,
    this.borrowerName = '',
    this.borrowedOn,
    this.damage = 0,
    this.damageDescription = '',
    this.damageReporter = '',
    this.damageReportedOn,
  });

  /// Consumables and items with many pieces have no fixed quantity: any
  /// amount can be checked out, and they count as one piece.
  bool get unlimited => quantity == 0;

  /// Pieces this entry counts as in totals.
  int get countedQuantity => unlimited ? 1 : quantity;

  /// The status as shown on the item's tag: personal items show who has
  /// them, e.g. "Anna-Lena M.".
  String get statusLabel => status == personal && borrowerName.isNotEmpty
      ? shortName(borrowerName)
      : status;

  /// Whether [other] is the same thing in the same condition, only possibly
  /// with a different status, borrower or quantity.
  bool isSameKindAs(ItemData other) =>
      category == other.category &&
      name == other.name &&
      description == other.description &&
      location == other.location &&
      damage == other.damage &&
      damageDescription == other.damageDescription &&
      damageReporter == other.damageReporter &&
      damageReportedOn == other.damageReportedOn;

  factory ItemData.fromMap(
    String id,
    String category,
    Map<String, dynamic> data,
  ) {
    return ItemData(
      id: id,
      category: category,
      name: data['name'] ?? '',
      quantity: data['quantity'] ?? 1,
      description: data['description'] ?? '',
      // Items created before locations existed have none yet.
      location: data['location'] ?? '',
      status: data['status'] ?? 'Verfügbar',
      borrowerName: data['borrowerName'] ?? '',
      borrowedOn: (data['borrowedOn'] as Timestamp?)?.toDate(),
      damage: data['damage'] ?? 0,
      damageDescription: data['damageDescription'] ?? '',
      damageReporter: data['damageReporter'] ?? '',
      damageReportedOn: (data['damageReportedOn'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'quantity': quantity,
      'description': description,
      'location': location,
      'status': status,
      'borrowerName': borrowerName,
      'borrowedOn': borrowedOn == null ? null : Timestamp.fromDate(borrowedOn!),
      'damage': damage,
      'damageDescription': damageDescription,
      'damageReporter': damageReporter,
      'damageReportedOn': damageReportedOn == null
          ? null
          : Timestamp.fromDate(damageReportedOn!),
    };
  }
}
