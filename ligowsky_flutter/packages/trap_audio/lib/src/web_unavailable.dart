/// Stands in for the native-only parts of trap_audio on the web: the microphone capture through `dart:ffi` and the
/// live timer's isolate. The barrel exports this file in their place, so the web build never loads them. The web
/// demo runs its timer from `DemoTimer` and never reaches them; the native app is unchanged.
library;
