package com.arthagnanam.ligowsky

import io.flutter.embedding.android.FlutterActivity

/**
 * The app's one screen. Since phase A7 it holds no code of its own: the channels it had in phases A5 and A6
 * (`ligowsky/screen`, `ligowsky/folders`, `ligowsky/share`, `ligowsky/files`) moved, unchanged, into the trap_platform
 * plugin, so no Android-only code is left outside trap_audio and trap_platform (fixed decision 9).
 */
class MainActivity : FlutterActivity()
