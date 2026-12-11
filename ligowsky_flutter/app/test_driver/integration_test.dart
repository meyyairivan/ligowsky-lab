// The host side of `flutter drive` for the integration tests (phase A8): `flutter test` runs them only in debug
// mode, `flutter drive --profile` runs the same files on an AOT-compiled build with R8, the closest Flutter allows
// to a release build (a release build has no VM service for a test to talk to).
//
//   flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/round_test.dart
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
