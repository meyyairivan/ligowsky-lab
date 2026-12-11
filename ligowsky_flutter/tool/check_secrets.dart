// Gate A8 row 8: fails when a signing key, a key.properties or a password-like line is in the repository.
//
//   dart run tool/check_secrets.dart            checks the whole repository (the folder above ligowsky_flutter)
//   dart run tool/check_secrets.dart <folder>   checks that folder
//
// Exit code 0 when clean, 1 with one line per finding (`path[:line]: reason`). The value of a line is never printed.
// Scripts/android-release.ps1 runs it before a release, and also greps for the same things itself.
//
// Left out: build outputs and tool caches (build, .dart_tool, .gradle, .cxx, .idea, node_modules, Pods,
// DerivedData), which are made on this machine and never shipped as source, and binary files for the line check.

import 'dart:io';

/// Folders made by builds and tools, never source.
const skippedFolders = {
  'build',
  '.dart_tool',
  '.gradle',
  '.cxx',
  '.idea',
  'node_modules',
  'Pods',
  'DerivedData',
  '.git',
  '.kotlin',
};

/// File names that are a key or hold one.
final keyFileName = RegExp(
  r'(^key\.properties$|^keystore\.properties$|\.jks$|\.keystore$|\.p12$|\.pfx$|\.pem$|\.p8$|\.mobileprovision$|'
  r'^upload-keystore|^google-services\.json$|^service-account.*\.json$)',
  caseSensitive: false,
);

/// A signing password set to a literal value, in any text file (Gradle, a script, a doc, code).
final signingPasswordLine = RegExp(
  r'''((store_?password|key_?password|keystore_?password|signing_?password|storepass|keypass)["']?\s*[=:]\s*|'''
  r'''-(storepass|keypass|srcstorepass|deststorepass)\s+)["']?[^\s"'$<>{}()\[\]]{6,}''',
  caseSensitive: false,
);

/// Any password, secret or key set to a literal value, in a configuration file. Source code and tests are left to
/// [signingPasswordLine]: this is a sign-in app, and its code and tests name passwords (the tests use made-up ones).
final configSecretLine = RegExp(
  r'''^\s*["']?[\w.-]*(password|passwd|secret|token|api_?key|private_?key)[\w.-]*["']?\s*[=:]\s*["']?[^\s"'$<>{}()\[\]]{6,}''',
  caseSensitive: false,
);

/// A private key block.
final privateKeyBlock = RegExp(r'-----BEGIN (RSA |EC |OPENSSH |ENCRYPTED |DSA )?PRIVATE KEY-----');

/// A JSON Web Token (the shape of the Supabase keys the 7.x web app carried).
final jsonWebToken = RegExp(r'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}');

/// Text files the line check reads.
final textFile = RegExp(
  r'\.(dart|kt|kts|gradle|properties|java|swift|c|h|cpp|yaml|yml|json|xml|plist|md|txt|sh|ps1|py|js|html|cfg|ini|env|pro|toml|xcconfig)$|^\.env',
  caseSensitive: false,
);

/// Configuration files, where any literal secret counts.
final configFile = RegExp(
  r'\.(properties|gradle|kts|yaml|yml|json|plist|cfg|ini|env|toml|xcconfig)$|^\.env',
  caseSensitive: false,
);

/// Lines that look like a setting but read the value from somewhere else, or are a template's placeholder.
final allowed = <RegExp>[
  RegExp(r'getProperty\(|getenv|System\.getenv|\$env:|:env\b|Environment|\bnull\b'),
  RegExp(r'<[^>]+>|CHANGE_ME|placeholder|example|\.\.\.', caseSensitive: false),
];

/// One finding per line or file.
List<String> findSecrets(String rootPath) {
  final root = Directory(rootPath).absolute;
  final findings = <String>[];
  final prefix = root.path.length + 1;
  void walk(Directory dir) {
    final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false)..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException {
      return;
    }
    for (final e in entries) {
      final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (e is Directory) {
        if (!skippedFolders.contains(name)) walk(e);
        continue;
      }
      if (e is! File) continue;
      final rel = e.path.substring(prefix).replaceAll(r'\', '/');
      if (keyFileName.hasMatch(name)) {
        findings.add('$rel: a signing key or key file must not be in the repository');
        continue;
      }
      if (!textFile.hasMatch(name) || e.lengthSync() > 4 * 1024 * 1024) continue;
      final String text;
      try {
        text = e.readAsStringSync();
      } on FileSystemException {
        continue;
      }
      final config = configFile.hasMatch(name);
      final lines = text.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (privateKeyBlock.hasMatch(line)) {
          findings.add('$rel:${i + 1}: a private key block');
        } else if (jsonWebToken.hasMatch(line)) {
          findings.add('$rel:${i + 1}: a token (value not shown)');
        } else if ((signingPasswordLine.hasMatch(line) || (config && configSecretLine.hasMatch(line))) &&
            !allowed.any((a) => a.hasMatch(line))) {
          findings.add('$rel:${i + 1}: a password-like line (value not shown)');
        }
      }
    }
  }

  walk(root);
  return findings;
}

void main(List<String> args) {
  final root = args.isEmpty ? Directory.current.parent.path : args.single;
  final findings = findSecrets(root);
  for (final f in findings) {
    stdout.writeln(f);
  }
  stdout.writeln(
    findings.isEmpty
        ? 'check_secrets: no keystore, key.properties, private key or password-like line in ${Directory(root).absolute.path}'
        : 'check_secrets: ${findings.length} finding(s)',
  );
  exitCode = findings.isEmpty ? 0 : 1;
}
