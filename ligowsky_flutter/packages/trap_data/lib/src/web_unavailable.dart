/// Stands in for the native-only storage of trap_data on the web: the SQLite database (`dart:ffi`) and the drift
/// repository on it. The barrel exports this file in their place, so the web build never loads them. The web demo
/// keeps its rounds in memory (`InMemoryRoundRepository`) and never reaches them; the native app is unchanged.
library;
