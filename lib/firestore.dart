import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// The five age groups that can check out material.
const List<String> ageGroups = ['Bieber', 'WiWö', 'GusP', 'CaEx', 'RaRo'];

/// All states an item can be in.
const List<String> itemStatuses = ['Verfügbar', 'Persönlich', ...ageGroups];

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
  /// damage report of an item. Only the damage fields are touched.
  Future<void> setDamageReport(ItemData item, int damage, String description) {
    return _db.collection(item.category).doc(item.id).update({
      'damage': damage,
      'damageDescription': description,
    });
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
  String status;
  int damage;
  String damageDescription;
  int quantity;

  ItemData({
    this.id = '',
    required this.name,
    this.quantity = 1,
    required this.category,
    required this.description,
    required this.status,
    this.damage = 0,
    this.damageDescription = '',
  });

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
      status: data['status'] ?? 'Verfügbar',
      damage: data['damage'] ?? 0,
      damageDescription: data['damageDescription'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'quantity': quantity,
      'description': description,
      'status': status,
      'damage': damage,
      'damageDescription': damageDescription,
    };
  }
}
