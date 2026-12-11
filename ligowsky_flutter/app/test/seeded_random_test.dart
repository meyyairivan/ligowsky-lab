// The demo's generator in BigInt (so the web gets the same numbers) must equal the 64-bit wrapping int form it
// replaced, for every seed the demo uses and for negative and large ones too.
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/demo_mode.dart';

/// The previous int form (valid on the VM, where ints wrap at 64 bits).
final class _IntForm {
  _IntForm(this._state);
  int _state;
  double unit() {
    _state = _state * 6364136223846793005 + 1442695040888963407;
    return (_state >>> 11) / 9007199254740992;
  }
}

void main() {
  test('the BigInt generator gives the same numbers as the wrapping int form', () {
    for (final seed in [20261022, 0, 1, -1, -987654321, 9223372036854775807, -9223372036854775808]) {
      final a = SeededRandom(seed), b = _IntForm(seed);
      for (var i = 0; i < 5000; i++) {
        expect(a.unit(), b.unit(), reason: 'seed $seed, draw $i');
      }
    }
  });
}
