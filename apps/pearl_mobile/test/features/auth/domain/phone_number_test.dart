import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/features/auth/domain/phone_number.dart';
void main(){
 group('PhoneNumber.normalise',(){
  test('accepts E.164 international numbers',(){expect(PhoneNumber.normalise('+256 772 858 678'),'+256772858678');});
  test('rejects local numbers without country code',(){expect(PhoneNumber.normalise('0772858678'),isNull);});
  test('rejects too-short and malformed values',(){expect(PhoneNumber.normalise('+1'),isNull); expect(PhoneNumber.normalise('abc'),isNull);});
  test('rejects leading zero after plus',(){expect(PhoneNumber.normalise('+0256772858678'),isNull);});
 });
}
