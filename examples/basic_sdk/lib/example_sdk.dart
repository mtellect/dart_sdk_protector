import 'src/engine.dart';
import 'src/models.dart';

export 'src/models.dart' show PublicResult;

class ExampleSDK {
  final Engine _engine = Engine();

  /// Runs the proprietary processing pipeline.
  PublicResult processData(int value) {
    return _engine.process(value);
  }

  /// Creates a deterministic example token.
  String createToken(String input) {
    return _engine.tokenize(input);
  }
}
