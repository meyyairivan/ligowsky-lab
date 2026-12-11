/// The file, folder, platform and isolate members the app uses, from one import.
///
/// On Android and desktop this is `dart:io` and `dart:isolate` unchanged. On the web (the demo build, phase W1) the
/// same names come from `src/io_web.dart`: files and folders live in memory and vanish on reload, there is no
/// network, no `Process`, and `Isolate.run` runs the work on the calling thread. Code outside this package imports
/// `package:trap_io/trap_io.dart` and never `dart:io` directly.
library;

export 'src/io_native.dart' if (dart.library.js_interop) 'src/io_web.dart';
