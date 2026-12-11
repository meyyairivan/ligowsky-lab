// Writes a synthetic recording and its fixture JSON, to try the runner (and the Swift FileAnalyzer on the same
// WAV) before a range recording exists:
//   dart run bin/make_synthetic.dart <folder>
// It is NOT a regression fixture: never put its output in Tools/detector-fixtures.
import 'dart:io';

import 'package:ligowsky_spike/detector/synth.dart';
import 'package:ligowsky_spike/detector/wav.dart';

void main(List<String> args) {
  // build/wav is where the Swift comparison test looks for WAV files (and it is not committed).
  final dir = args.isEmpty ? 'build/wav' : args.first;
  Directory(dir).createSync(recursive: true);
  writeWav16('$dir/synthetic.wav', 48000, 1, synth([(0.600, 0.400), (0.750, null), (0.480, 0.350)]));
  File('$dir/synthetic.json').writeAsStringSync('{"name":"synthetic call and shots","audio":"synthetic.wav",'
      '"targets":[{"firstMs":600,"secondMs":1000},{"firstMs":750,"secondMs":null},{"firstMs":480,"secondMs":830}]}');
  stdout.writeln('$dir/synthetic.json');
}
