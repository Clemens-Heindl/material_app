import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// All states an item can be in.
const List<String> itemStatuses = [
  'Verfügbar',
  'Persönlich',
  'Bieber',
  'WiWö',
  'GusP',
  'CaEx',
  'RaRo',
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

  /// Live list of all category names.
  Stream<List<String>> watchCategories() {
    return _categoriesDoc.snapshots().map(
          (snapshot) =>
              List<String>.from(snapshot.data()?['categories'] ?? const []),
        );
  }

  /// Live list of all items in the given category, sorted by name.
  Stream<List<ItemData>> watchItems(String category) {
    return _db.collection(category).orderBy('name').snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => ItemData.fromMap(doc.id, category, doc.data()))
              .toList(),
        );
  }

  Future<void> addItem(ItemData item) async {
    try {
      await _db.collection(item.category).add(item.toMap());
    } catch (e) {
      debugPrint('Error adding item: $e');
    }
  }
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
      String id, String category, Map<String, dynamic> data) {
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
