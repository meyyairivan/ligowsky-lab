/// Web (the demo build, phase W1): the members of `dart:io` and `dart:isolate` the app uses, with no native code.
///
/// Files and folders live in memory and are gone on reload, which is what a web demo wants: nothing a visitor does
/// reaches a disk. There is no network (weather reports "not available") and no process to run. The names and
/// signatures follow `dart:io`, so the code that uses them is the same on every platform.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

export 'zlib_web.dart' show ZLibCodec, zlib;

/// The platform, as `dart:io` reports it. The web is none of the native systems.
abstract final class Platform {
  /// The separator of path segments on the web stand-in.
  static const String pathSeparator = '/';

  /// Line terminator of text files.
  static const String lineTerminator = '\n';

  /// Never true on the web.
  static const bool isWindows = false;

  /// Never true on the web.
  static const bool isMacOS = false;

  /// Never true on the web.
  static const bool isLinux = false;

  /// Never true on the web.
  static const bool isAndroid = false;

  /// Never true on the web.
  static const bool isIOS = false;

  /// The name of this platform.
  static String get operatingSystem => 'web';

  /// The version of this platform.
  static String get operatingSystemVersion => 'web';

  /// The environment variables: none on the web.
  static Map<String, String> get environment => const {};

  /// The locale of the page is not read; the app formats numbers and dates itself.
  static String get localeName => 'en_US';
}

/// An operating-system error, as `dart:io` has it (the web stand-in has none, so its code is -1).
class OSError {
  /// Makes the error.
  const OSError([this.message = '', this.errorCode = -1]);

  /// What the system said.
  final String message;

  /// The system's error number.
  final int errorCode;

  @override
  String toString() => 'OS Error: $message, errno = $errorCode';
}

/// A file or folder operation failed, as `dart:io` reports it.
class FileSystemException implements Exception {
  /// Makes the exception for [message] about [path].
  const FileSystemException([this.message = '', this.path = '', this.osError]);

  /// The exception for a path that does not exist.
  factory FileSystemException.notFound(String path) => FileSystemException('No such file or directory', path);

  /// What went wrong.
  final String message;

  /// The path, when there is one.
  final String path;

  /// The system error behind it, when there is one (never on the web).
  final OSError? osError;

  @override
  String toString() => path.isEmpty ? 'FileSystemException: $message' : 'FileSystemException: $message, $path';
}

/// A network connection failed, as `dart:io` reports it. The web stand-in has no network.
class SocketException implements Exception {
  /// Makes the exception with [message].
  const SocketException(this.message, {this.osError});

  /// What went wrong.
  final String message;

  /// The system error behind it, when there is one (never on the web).
  final OSError? osError;

  @override
  String toString() => 'SocketException: $message';
}

/// An HTTP exchange failed, as `dart:io` reports it.
class HttpException implements Exception {
  /// Makes the exception with [message].
  const HttpException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => 'HttpException: $message';
}

/// A TLS handshake failed, as `dart:io` reports it.
class TlsException implements Exception {
  /// Makes the exception with [message].
  const TlsException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => 'TlsException: $message';
}

/// The stat of a file: its size and when it was written.
class FileStat {
  const FileStat._(this.size, this.modified);

  /// Size in bytes.
  final int size;

  /// When the file was last written.
  final DateTime modified;
}

/// The files and folders of the web stand-in. One map for each, keyed by normalised path.
final class _Store {
  static final Map<String, Uint8List> files = {};
  static final Map<String, DateTime> modified = {};
  static final Set<String> folders = {'/'};

  static void writeFile(String path, Uint8List bytes) {
    ensureFolder(_parentOf(path));
    files[path] = bytes;
    modified[path] = DateTime.now();
  }

  static void ensureFolder(String path) {
    var p = path;
    while (true) {
      folders.add(p);
      if (p == '/' || p == '.') return;
      p = _parentOf(p);
    }
  }
}

String _normalise(String path) {
  var s = path.replaceAll('\\', '/');
  while (s.length > 1 && s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

String _parentOf(String path) {
  final i = path.lastIndexOf('/');
  if (i < 0) return '.';
  if (i == 0) return '/';
  return path.substring(0, i);
}

/// A file or folder, as `dart:io` has it.
abstract class FileSystemEntity {
  FileSystemEntity._(String path) : _path = _normalise(path);

  final String _path;

  /// The path as given, with `/` separators.
  String get path => _path;

  /// The folder that holds this entry.
  Directory get parent => Directory(_parentOf(_path));

  /// The entry as a `file:` style URI with its path segments.
  Uri get uri => Uri(path: _path);

  /// Deletes the entry (a folder only when empty, unless [recursive]).
  Future<FileSystemEntity> delete({bool recursive = false});

  @override
  String toString() => "$runtimeType: '$path'";
}

/// A file in memory.
class File extends FileSystemEntity {
  /// The file at [path].
  File(super.path) : super._();

  /// The same file (paths are absolute already on the web).
  File get absolute => this;

  Uint8List _bytes() {
    final b = _Store.files[path];
    if (b == null) throw FileSystemException.notFound(path);
    return b;
  }

  /// Whether the file exists.
  Future<bool> exists() async => existsSync();

  /// Whether the file exists.
  bool existsSync() => _Store.files.containsKey(path);

  /// The bytes of the file.
  Future<Uint8List> readAsBytes() async => readAsBytesSync();

  /// The bytes of the file.
  Uint8List readAsBytesSync() => Uint8List.fromList(_bytes());

  /// The text of the file.
  Future<String> readAsString({Encoding encoding = utf8}) async => readAsStringSync(encoding: encoding);

  /// The text of the file.
  String readAsStringSync({Encoding encoding = utf8}) => encoding.decode(_bytes());

  /// The lines of the file.
  Future<List<String>> readAsLines({Encoding encoding = utf8}) async => readAsLinesSync(encoding: encoding);

  /// The lines of the file.
  List<String> readAsLinesSync({Encoding encoding = utf8}) =>
      const LineSplitter().convert(readAsStringSync(encoding: encoding));

  /// Replaces the file with [bytes] and creates its folder.
  Future<File> writeAsBytes(List<int> bytes, {bool flush = false}) async {
    writeAsBytesSync(bytes);
    return this;
  }

  /// Replaces the file with [bytes] and creates its folder.
  void writeAsBytesSync(List<int> bytes, {bool flush = false}) => _Store.writeFile(path, Uint8List.fromList(bytes));

  /// Replaces the file with [contents] and creates its folder.
  Future<File> writeAsString(String contents, {Encoding encoding = utf8, bool flush = false}) async {
    writeAsStringSync(contents, encoding: encoding);
    return this;
  }

  /// Replaces the file with [contents] and creates its folder.
  void writeAsStringSync(String contents, {Encoding encoding = utf8, bool flush = false}) =>
      _Store.writeFile(path, Uint8List.fromList(encoding.encode(contents)));

  /// The size in bytes.
  Future<int> length() async => lengthSync();

  /// The size in bytes.
  int lengthSync() => _bytes().length;

  /// When the file was last written.
  Future<DateTime> lastModified() async => _Store.modified[path] ?? (throw FileSystemException.notFound(path));

  /// The stat of the file.
  Future<FileStat> stat() async => statSync();

  /// The stat of the file.
  FileStat statSync() => FileStat._(_bytes().length, _Store.modified[path] ?? DateTime.now());

  /// Creates an empty file if there is none.
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    createSync(recursive: recursive, exclusive: exclusive);
    return this;
  }

  /// Creates an empty file if there is none.
  void createSync({bool recursive = false, bool exclusive = false}) {
    if (exclusive && existsSync()) throw FileSystemException('File exists', path);
    if (!existsSync()) _Store.writeFile(path, Uint8List(0));
  }

  /// Moves the file to [newPath].
  Future<File> rename(String newPath) async {
    renameSync(newPath);
    return File(newPath);
  }

  /// Moves the file to [newPath].
  void renameSync(String newPath) {
    final bytes = _bytes();
    final target = _normalise(newPath);
    _Store.files.remove(path);
    _Store.writeFile(target, bytes);
    _Store.modified.remove(path);
  }

  /// Copies the file to [newPath].
  Future<File> copy(String newPath) async {
    final target = _normalise(newPath);
    _Store.writeFile(target, Uint8List.fromList(_bytes()));
    return File(target);
  }

  /// Deletes the file. Throws when it does not exist, as `dart:io` does.
  @override
  Future<File> delete({bool recursive = false}) async {
    deleteSync();
    return this;
  }

  /// Deletes the file. Throws when it does not exist, as `dart:io` does.
  void deleteSync({bool recursive = false}) {
    if (_Store.files.remove(path) == null) throw FileSystemException.notFound(path);
    _Store.modified.remove(path);
  }
}

/// A folder in memory.
class Directory extends FileSystemEntity {
  /// The folder at [path].
  Directory(super.path) : super._();

  /// The working folder: the root of the web stand-in.
  static Directory get current => Directory('/');

  /// The temporary folder: the web stand-in has one, `/tmp`.
  static Directory get systemTemp => Directory('/tmp');

  /// Creates a new folder under this one whose name starts with [prefix].
  Future<Directory> createTemp([String prefix = '']) async {
    var n = _Store.folders.length;
    late Directory d;
    do {
      d = Directory('$path/$prefix${n++}');
    } while (d.existsSync());
    d.createSync(recursive: true);
    return d;
  }

  /// The same folder (paths are absolute already on the web).
  Directory get absolute => this;

  /// Whether the folder exists.
  Future<bool> exists() async => existsSync();

  /// Whether the folder exists.
  bool existsSync() => _Store.folders.contains(path);

  /// Creates the folder; with [recursive] its missing parents too.
  Future<Directory> create({bool recursive = false}) async {
    createSync(recursive: recursive);
    return this;
  }

  /// Creates the folder; with [recursive] its missing parents too.
  void createSync({bool recursive = false}) => _Store.ensureFolder(path);

  /// The entries directly in the folder (or below it with [recursive]).
  Stream<FileSystemEntity> list({bool recursive = false, bool followLinks = false}) =>
      Stream.fromIterable(listSync(recursive: recursive));

  /// The entries directly in the folder (or below it with [recursive]).
  List<FileSystemEntity> listSync({bool recursive = false, bool followLinks = false}) {
    final prefix = path == '/' ? '/' : '$path/';
    final out = <FileSystemEntity>[];
    for (final f in _Store.files.keys) {
      if (!f.startsWith(prefix)) continue;
      if (!recursive && _parentOf(f) != path) continue;
      out.add(File(f));
    }
    for (final d in _Store.folders) {
      if (d == path || !d.startsWith(prefix)) continue;
      if (!recursive && _parentOf(d) != path) continue;
      out.add(Directory(d));
    }
    return out;
  }

  /// Deletes the folder; with [recursive] everything in it too.
  @override
  Future<Directory> delete({bool recursive = false}) async {
    deleteSync(recursive: recursive);
    return this;
  }

  /// Deletes the folder; with [recursive] everything in it too.
  void deleteSync({bool recursive = false}) {
    final prefix = path == '/' ? '/' : '$path/';
    final inside = _Store.files.keys.where((f) => f.startsWith(prefix)).toList();
    if (!recursive && (inside.isNotEmpty || _Store.folders.any((d) => d != path && d.startsWith(prefix)))) {
      throw FileSystemException('Directory not empty', path);
    }
    for (final f in inside) {
      _Store.files.remove(f);
      _Store.modified.remove(f);
    }
    _Store.folders.removeWhere((d) => d == path || d.startsWith(prefix));
  }
}

/// An HTTP client. The web stand-in has no network: every request fails the way an offline phone does, so the
/// weather line reports that it is not available.
class HttpClient {
  /// How long a connection may take (ignored: nothing connects).
  Duration? connectionTimeout;

  /// How long an idle connection is kept (ignored).
  Duration? idleTimeout;

  /// Whether responses are decompressed (ignored).
  bool autoUncompress = true;

  /// The User-Agent header (ignored).
  String? userAgent;

  /// Starts a GET of [url]. Always fails on the web.
  Future<HttpClientRequest> getUrl(Uri url) =>
      Future<HttpClientRequest>.error(const SocketException('No network on the web demo'));

  /// Closes the client.
  void close({bool force = false}) {}
}

/// Headers of a request (never sent on the web).
class HttpHeaders {
  /// Sets a header.
  void set(String name, Object value) {}
}

/// A request (the web stand-in never creates one).
class HttpClientRequest {
  /// The headers.
  final HttpHeaders headers = HttpHeaders();

  /// Whether redirects are followed (ignored).
  bool followRedirects = true;

  /// Whether the connection is kept open (ignored).
  bool persistentConnection = true;

  /// Sends the request.
  Future<HttpClientResponse> close() => Future<HttpClientResponse>.error(const SocketException('No network'));
}

/// A response (the web stand-in never creates one).
class HttpClientResponse extends Stream<List<int>> {
  /// The HTTP status.
  int get statusCode => 0;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => const Stream<List<int>>.empty().listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
}

/// Runs [computation] and completes with its result. On the web there are no isolates, so it runs on the calling
/// thread (`dart:isolate`'s `Isolate.run` on native).
abstract final class Isolate {
  /// Resumes the isolate before its next event (kept for the native API).
  static const int beforeNextEvent = 0;

  /// Stops the isolate at once (kept for the native API).
  static const int immediate = 1;

  /// Runs [computation] and completes with its result.
  static Future<R> run<R>(FutureOr<R> Function() computation, {String? debugName}) async => await computation();
}
