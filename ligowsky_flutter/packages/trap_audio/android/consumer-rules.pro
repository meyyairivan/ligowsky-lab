# R8 rules the app's release build takes from trap_audio (phase A8).
#
# The plugin is created by Flutter's GeneratedPluginRegistrant and its method-channel handlers are reached by name
# from Dart; the package is about 10 KB, so it is kept whole and a release stack trace stays readable.
-keep class com.arthagnanam.ligowsky.trap_audio.** { *; }
#
# The C capture (src/main/cpp/capture.c, libtrap_audio.so) is reached from Dart through dart:ffi by its exported
# cn_* symbols, never through JNI: no Java class is looked up from C, so it needs no rule here. R8 does not touch
# .so files.
