import 'models.dart';

/// Internal implementation.
///
/// This class is not exported from the public entrypoint, so it does not
/// appear in the generated public API stubs.
class Engine {
  static const int _rounds = 6;

  String tokenize(String input) {
    var value = input;
    for (var i = 0; i < _rounds; i++) {
      value = _mix(value, i);
    }
    return 'EX_${_checksum(value).toRadixString(16)}_$value';
  }

  PublicResult process(int value) {
    var mixed = value;
    for (var i = 0; i < _rounds; i++) {
      mixed = ((mixed * 31) ^ (mixed >> 3)) & 0x7fffffff;
    }
    return PublicResult(mixed, 'EXAMPLE_PROCESSED');
  }

  String _mix(String value, int round) {
    final codeUnits = value.codeUnits;
    final shifted = <int>[
      for (var i = 0; i < codeUnits.length; i++)
        (codeUnits[i] + round * 17) & 0xff,
    ];
    return String.fromCharCodes(shifted.reversed);
  }

  int _checksum(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
