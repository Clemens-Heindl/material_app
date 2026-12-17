import 'package:flutter_test/flutter_test.dart';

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
}
