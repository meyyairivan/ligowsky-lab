// Fails when a screen hard-codes a colour, a font or a size instead of using a `trap_design` token
// (phase A1, build item 5; rule 6 of docs/android/phases.md).
//
//   dart run tool/check_hardcoded.dart            checks app/lib and packages/*/lib except trap_design
//   dart run tool/check_hardcoded.dart <folder>…  checks the given folders
//
// Exit code 0 when clean, 1 with one line per finding (`file:line: kind: code`).
//
// What counts as hard-coded, outside `packages/trap_design`:
//   colour   Color(0x…), Color.fromARGB/fromRGBO/from(…), Colors.…, CupertinoColors.…
//   font     fontSize: <number>, fontFamily: '<name>'
//   size     a number other than 0 given to EdgeInsets.…(…), BorderRadius/Radius.circular(…), or to one of the named
//            arguments in [_sizeArguments] (width, height, spacing, radius …)
// A number that multiplies or divides a token (`BWMetrics.s12 * 2`) is allowed; so is 0 and `double.infinity`.

import 'dart:io';

/// Named arguments that take a size in dp.
const _sizeArguments = [
  'width',
  'height',
  'size',
  'spacing',
  'runSpacing',
  'overflowSpacing',
  'mainAxisSpacing',
  'crossAxisSpacing',
  'blurRadius',
  'spreadRadius',
  'strokeWidth',
  'letterSpacing',
  'wordSpacing',
  'radius',
  'elevation',
  'thickness',
  'indent',
  'endIndent',
  'minHeight',
  'minWidth',
  'maxHeight',
  'maxWidth',
  'itemExtent',
  'iconSize',
  'dimension',
];

/// A number literal that is not part of an identifier and is not a factor (`* 2`, `/ 2`).
final _literal = RegExp(r'(?<![\w.])(?<![*/]\s*)(\d+\.?\d*|\.\d+)(?![\w.]*\w)(?!\s*[*/])');

bool _hasSize(String code) => _literal.allMatches(code).any((m) => double.parse(m.group(1)!) != 0);

/// Blanks out comments and string literals, keeping every character position and line break.
String _strip(String source) {
  final out = StringBuffer();
  var i = 0;
  String blank(String s) => s.replaceAll(RegExp(r'[^\n]'), ' ');
  while (i < source.length) {
    final rest = source.substring(i);
    final lineComment = RegExp(r'^//[^\n]*').firstMatch(rest);
    final blockComment = RegExp(r'^/\*[\s\S]*?\*/').firstMatch(rest);
    final string =
        RegExp(r"^r?'''[\s\S]*?'''").firstMatch(rest) ??
        RegExp(r'^r?"""[\s\S]*?"""').firstMatch(rest) ??
        RegExp(r"^r?'(?:\\.|[^'\\\n])*'").firstMatch(rest) ??
        RegExp(r'^r?"(?:\\.|[^"\\\n])*"').firstMatch(rest);
    final match = lineComment ?? blockComment ?? string;
    if (match != null) {
      // keep the quotes of a string so `fontFamily: '` is still seen
      final text = match.group(0)!;
      out.write(identical(match, string) ? "'${blank(text.substring(1, text.length - 1))}'" : blank(text));
      i += text.length;
    } else {
      out.write(source[i]);
      i++;
    }
  }
  return out.toString();
}

/// The text between the parenthesis at [open] and its match.
String _arguments(String code, int open) {
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    if (code[i] == '(') depth++;
    if (code[i] == ')' && --depth == 0) return code.substring(open + 1, i);
  }
  return code.substring(open + 1);
}

/// The findings in one Dart [source]; [path] is only used in the messages.
List<String> findHardcoded(String source, String path) {
  final code = _strip(source);
  final lines = source.split('\n');
  final found = <(int, String)>{};
  int lineOf(int offset) => '\n'.allMatches(code.substring(0, offset)).length;
  void add(int offset, String kind) => found.add((lineOf(offset), kind));

  for (final m in RegExp(r'\bColor\(\s*0x|\bColor\.from\w*\(|\b(?:Cupertino)?Colors\.\w+').allMatches(code)) {
    add(m.start, 'colour');
  }
  for (final m in RegExp(r"\bfontSize\s*:\s*[\d.]|\bfontFamily\s*:\s*'").allMatches(code)) {
    add(m.start, 'font');
  }
  for (final m in RegExp(
    r'\b(?:EdgeInsets(?:Directional)?\.\w+|(?:BorderRadius|Radius)\.circular)\(',
  ).allMatches(code)) {
    if (_hasSize(_arguments(code, m.end - 1))) add(m.start, 'size');
  }
  final named = RegExp('\\b(?:${_sizeArguments.join('|')})\\s*:\\s*([^,;\\n)\\]}]*)');
  for (final m in named.allMatches(code)) {
    if (_hasSize(m.group(1)!)) add(m.start, 'size');
  }

  final sorted = found.toList()..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final (line, kind) in sorted) '$path:${line + 1}: $kind: ${lines[line].trim()}'];
}

/// The `lib` folders checked by default, relative to the workspace root.
List<Directory> defaultFolders(Directory root) => [
  Directory('${root.path}/app/lib'),
  for (final package in Directory('${root.path}/packages').listSync().whereType<Directory>())
    if (!package.path.replaceAll(r'\', '/').endsWith('/trap_design')) Directory('${package.path}/lib'),
];

/// The findings in every Dart file under [folders].
List<String> checkFolders(Iterable<Directory> folders) => [
  for (final folder in folders)
    if (folder.existsSync())
      for (final file
          in folder.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList()
            ..sort((a, b) => a.path.compareTo(b.path)))
        ...findHardcoded(file.readAsStringSync(), file.path.replaceAll(r'\', '/')),
];

void main(List<String> arguments) {
  final folders = arguments.isEmpty ? defaultFolders(Directory.current) : arguments.map(Directory.new).toList();
  final files = [
    for (final folder in folders)
      if (folder.existsSync())
        ...folder.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
  ];
  final findings = checkFolders(folders);
  findings.forEach(stdout.writeln);
  stdout.writeln(
    findings.isEmpty
        ? 'check_hardcoded: ${files.length} files in ${folders.length} folders, no hard-coded colours, fonts or sizes'
        : 'check_hardcoded: ${findings.length} hard-coded values; use trap_design tokens',
  );
  exitCode = findings.isEmpty ? 0 : 1;
}
