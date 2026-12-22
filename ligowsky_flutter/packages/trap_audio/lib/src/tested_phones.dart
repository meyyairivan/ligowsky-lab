// THE TESTED-PHONE LIST: a reviewed data file (gate A8, build item "the tested-phone table inside the app").
//
// What it decides: the audio check line on the Timer tab says "tested phone" only for a phone listed here, with the
// External microphone as its input; every other phone, or a listed phone on another input, reads "This phone is
// not tested for timing" and times exactly the same way (fixed decision 3 of docs/android/phases.md).
//
// Rules for changing it (docs/android/device-checklist.md, "Adding a phone to the list"):
//   * a phone is added only when its filled checklist is in docs/android/gates/A8/phones/, with 18 of 18 rows
//     passing with the External microphone, gate A8 row 2's regression table, and the owner's signed line;
//   * never a phone that was not certified, never "the same model as a certified one" from another seller or with
//     another Android version without its own checklist;
//   * `model` is `Build.MANUFACTURER + ' ' + Build.MODEL` exactly as the app's debug screen and support bundle show it;
//   * a change updates `reviewed` and `reviewer`, and `test/tested_phones_test.dart` checks every entry's file.
//
// Source: docs/android/gates/A8.md (rows 1 and 2). Last review below.

/// One certified phone.
final class TestedPhone {
  /// An entry of [TestedPhoneList.phones].
  const TestedPhone({required this.model, required this.checklist, required this.signed});

  /// `Build.MANUFACTURER MODEL`, as the plugin reports it (for example `samsung SM-S921B`).
  final String model;

  /// The filled checklist, relative to the repository root (`docs/android/gates/A8/phones/<file>.md`).
  final String checklist;

  /// The day the owner signed the checklist, `yyyy-mm-dd`.
  final String signed;
}

/// The reviewed list and when it was last reviewed.
abstract final class TestedPhoneList {
  /// Day of the last review, `yyyy-mm-dd`.
  static const reviewed = '2026-11-20';

  /// Who reviewed it, and on what.
  static const reviewer = 'Claude Code session of gate A8 (build part): no phone certified, the list stays empty';

  /// Where the evidence for an entry lives.
  static const source = 'docs/android/gates/A8.md rows 1 and 2; docs/android/gates/A8/phones/';

  /// The certified phones. Empty: no phone has a signed checklist yet (gate A8 rows 1 and 2 are open).
  static const phones = <TestedPhone>[];
}
