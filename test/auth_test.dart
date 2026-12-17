import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:material_app/auth.dart';

import 'package:material_app/firestore.dart';

void main() {
  test('Only firstname.surname is accepted as email', () {
    expect(isValidEmailLocalPart('max.mustermann'), isTrue);
    expect(isValidEmailLocalPart('Anna-Lena.Muster'), isTrue);
    expect(isValidEmailLocalPart('max'), isFalse);
    expect(isValidEmailLocalPart('max.'), isFalse);
    expect(isValidEmailLocalPart('max.muster.mann'), isFalse);
    expect(isValidEmailLocalPart('max1.mustermann'), isFalse);
  });

  test('The name is taken from the email', () {
    expect(nameFromEmail('max.mustermann$emailDomain'), 'Max Mustermann');
    expect(nameFromEmail('anna-lena.muster$emailDomain'), 'Anna-Lena Muster');
  });

  test('Personal items show who has them', () {
    expect(shortName('Anna-Lena Muster'), 'Anna-Lena M.');
    final item = ItemData(
      name: 'Stirnlampe',
      category: 'Sonstiges',
      description: '',
      location: '',
      status: personal,
      borrowerName: 'Max Mustermann',
    );
    expect(item.statusLabel, 'Max M.');
    item.status = 'CaEx';
    expect(item.statusLabel, 'CaEx');
  });

  test('Users may only check out for themselves and their age group', () {
    UserData user(String permission, List<String> ageGroups) => UserData(
      id: '',
      email: '',
      name: '',
      permission: permission,
      ageGroups: ageGroups,
    );
    expect(user(defaultPermission, []).allowedBorrowers, [personal]);
    expect(user(defaultPermission, ['RaRo', 'GuSp']).allowedBorrowers, [
      personal,
      'GuSp',
      'RaRo',
    ]);
    expect(user(adminPermission, []).allowedBorrowers, borrowers);
    expect(user(materialwartPermission, []).allowedBorrowers, borrowers);
    expect(user(materialwartPermission, []).isAdmin, isFalse);
  });

  testWidgets('Admins get the permissions of the role they view', (
    tester,
  ) async {
    UserData? seen;
    Future<void> pump(String permission, String? view) => tester.pumpWidget(
      UserScope(
        user: UserData(
          id: '',
          email: '',
          name: '',
          permission: permission,
          ageGroups: const [],
        ),
        view: view,
        child: Builder(
          builder: (context) {
            seen = UserScope.of(context);
            return const SizedBox();
          },
        ),
      ),
    );

    await pump(adminPermission, null);
    expect(seen!.isAdmin, isTrue);
    await pump(adminPermission, defaultPermission);
    expect(seen!.isMaterialAdmin, isFalse);
    // Only admins can view the app as another role.
    await pump(defaultPermission, adminPermission);
    expect(seen!.isAdmin, isFalse);
  });
}
