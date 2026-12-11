// Tests of the web stand-in. They import the web files directly, so they run on the VM too: the same code that the
// web build uses. The zlib tests compare with dart:io's own zlib (the VM has it).
import 'dart:convert';
import 'dart:io' as native;
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_io/src/io_web.dart' as web;
import 'package:trap_io/src/zlib_web.dart';

void main() {
  group('zlib (web)', () {
    test('decodes a known zlib stream', () {
      final packed = Uint8List.fromList([0x78, 0x9c, 0xcb, 0x48, 0xcd, 0xc9, 0xc9, 0x07, 0x00, 0x06, 0x2c, 0x02, 0x15]);
      expect(utf8.decode(zlib.decode(packed)), 'hello');
    });

    test('inflates what dart:io deflates: text, repeats, random bytes, empty', () {
      final random = Random(7);
      final inputs = <Uint8List>[
        Uint8List(0),
        Uint8List.fromList(utf8.encode('the quick brown fox ' * 2000)),
        Uint8List.fromList(List.generate(70000, (i) => (i * 31) & 0xff)),
        Uint8List.fromList(List.generate(90000, (_) => random.nextInt(256))),
      ];
      for (final input in inputs) {
        final packed = native.zlib.encode(input);
        expect(zlib.decode(packed), input, reason: 'length ${input.length}');
      }
    });

    test('its own stored output is read back by dart:io', () {
      final input = Uint8List.fromList(List.generate(150000, (i) => i % 251));
      final packed = zlib.encode(input);
      expect(native.zlib.decode(packed), input);
      expect(zlib.decode(packed), input);
    });

    test('refuses a stream that is not zlib', () {
      expect(() => zlib.decode(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7])), throwsFormatException);
    });
  });

  group('in-memory files and folders', () {
    test('a file is written, read back, sized and deleted', () async {
      final f = web.File('/data/notes/a.txt');
      expect(f.existsSync(), isFalse);
      await f.writeAsString('hello', flush: true);
      expect(f.existsSync(), isTrue);
      expect(await f.readAsString(), 'hello');
      expect(f.lengthSync(), 5);
      expect((await f.stat()).size, 5);
      await f.delete();
      expect(f.existsSync(), isFalse);
      expect(f.readAsStringSync, throwsA(isA<web.FileSystemException>()));
    });

    test('writing creates the folder; list finds direct entries; recursive finds all', () async {
      await web.File('/root/a.txt').writeAsBytes([1, 2]);
      await web.File('/root/sub/b.txt').writeAsBytes([3]);
      expect(await web.Directory('/root').exists(), isTrue);
      final direct = web.Directory('/root').listSync().map((e) => e.path).toSet();
      expect(direct, {'/root/a.txt', '/root/sub'});
      final all = web.Directory('/root').listSync(recursive: true).map((e) => e.path).toSet();
      expect(all, containsAll(['/root/a.txt', '/root/sub/b.txt', '/root/sub']));
    });

    test('rename moves a file and removes the old name', () async {
      final f = web.File('/x/old.json');
      await f.writeAsString('{}');
      await f.rename('/x/new.json');
      expect(f.existsSync(), isFalse);
      expect(web.File('/x/new.json').readAsStringSync(), '{}');
    });

    test('delete of a folder needs recursive when it is not empty', () async {
      await web.File('/y/z.txt').writeAsString('z');
      expect(() => web.Directory('/y').deleteSync(), throwsA(isA<web.FileSystemException>()));
      web.Directory('/y').deleteSync(recursive: true);
      expect(web.Directory('/y').existsSync(), isFalse);
      expect(web.File('/y/z.txt').existsSync(), isFalse);
    });

    test('paths: parent, Windows separators are read as slashes', () {
      expect(web.File('/a/b/c.png').parent.path, '/a/b');
      expect(web.File(r'\a\b\c.png').path, '/a/b/c.png');
      expect(web.File('c.png').parent.path, '.');
    });

    test('the platform is the web and has no separator surprises', () {
      expect(web.Platform.pathSeparator, '/');
      expect(web.Platform.isWindows, isFalse);
      expect(web.Platform.operatingSystem, 'web');
    });

    test('no network: an HTTP request fails the way an offline phone does', () async {
      await expectLater(web.HttpClient().getUrl(Uri.parse('https://example.org')), throwsA(isA<web.SocketException>()));
    });

    test('Isolate.run runs the work and returns its result', () async {
      expect(await web.Isolate.run(() => 6 * 7), 42);
    });
  });
}
