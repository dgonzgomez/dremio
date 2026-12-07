import 'package:dremio/dialogue_boost.dart';
import 'package:dremio/store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Dialogue boost is off until chosen and remembered once it is', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    expect(Store.instance.dialogueBoost, isFalse);
    Store.instance.dialogueBoost = true;
    expect(Store.instance.dialogueBoost, isTrue);
  });

  test('Dialogue boost only uses what the Fire TV player build includes', () {
    // The TV's FFmpeg is built with every filter disabled except overlay and equalizer.
    final filters = RegExp(r'(?:\[|,)([a-z_]+)=').allMatches(dialogueBoostOn['af']!).map((m) => m.group(1)).toSet();
    expect(filters, {'equalizer'});
    // The downmix is normalized, so a louder center can't push the mix past full scale.
    expect(dialogueBoostOn['audio-normalize-downmix'], 'yes');
    expect(double.parse(dialogueBoostOn['replaygain-fallback']!), lessThan(0));
  });
}
