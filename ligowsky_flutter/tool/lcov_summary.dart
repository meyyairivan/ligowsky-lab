// Line coverage of a package from the lcov file that `flutter test --coverage` writes.
//
//   dart run tool/lcov_summary.dart packages/trap_core/coverage/lcov.info 90
//
// Prints one line per source file and the total; with a second argument, exits 1 when the total is under that
// percentage (gate A2 row 6: trap_core at 90 % or more).

import 'dart:io';

/// Lines found and lines hit of one source file.
typedef FileCoverage = ({String file, int found, int hit});

/// Parses lcov [text]: `SF:` names a file, `DA:<line>,<hits>` is one line of it.
List<FileCoverage> parseLcov(String text) {
  final out = <FileCoverage>[];
  String? file;
  var found = 0, hit = 0;
  for (final line in text.split('\n').map((l) => l.trim())) {
    if (line.startsWith('SF:')) {
      file = line.substring(3).replaceAll(r'\', '/');
      found = 0;
      hit = 0;
    } else if (line.startsWith('DA:')) {
      final parts = line.substring(3).split(',');
      found += 1;
      if (parts.length > 1 && (int.tryParse(parts[1]) ?? 0) > 0) hit += 1;
    } else if (line == 'end_of_record' && file != null) {
      out.add((file: file, found: found, hit: hit));
      file = null;
    }
  }
  return out;
}

/// Hit lines over found lines, in percent; 100 when there are no lines.
double percent(int hit, int found) => found == 0 ? 100 : 100 * hit / found;

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/lcov_summary.dart <lcov.info> [minimum percent]');
    exit(2);
  }
  final input = File(args[0]);
  if (!input.existsSync()) {
    stderr.writeln('lcov_summary: ${args[0]} not found');
    exit(2);
  }
  final files = parseLcov(input.readAsStringSync())..sort((a, b) => a.file.compareTo(b.file));
  var found = 0, hit = 0;
  for (final f in files) {
    found += f.found;
    hit += f.hit;
    stdout.writeln(
      '${percent(f.hit, f.found).toStringAsFixed(1).padLeft(5)} %  ${f.hit.toString().padLeft(4)} / '
      '${f.found.toString().padRight(4)}  ${f.file}',
    );
  }
  final total = percent(hit, found);
  stdout.writeln('${total.toStringAsFixed(1).padLeft(5)} %  ${hit.toString().padLeft(4)} / $found  total');
  final minimum = args.length > 1 ? double.tryParse(args[1]) : null;
  if (minimum != null && total < minimum) {
    stderr.writeln('lcov_summary: ${total.toStringAsFixed(1)} % is under the minimum of $minimum %');
    exit(1);
  }
}
