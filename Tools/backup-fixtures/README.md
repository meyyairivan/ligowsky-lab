# Backup fixtures

Backup files **made by the Swift app**, for gate A3 row 3 of the Android plan (`docs/android/phases.md`): "A backup
file made by the Swift app restores, and exporting it again gives the same rounds field for field."

This folder is empty until the owner puts a file here. A file written by the Dart code does not count: the row is
about what the iPhone app writes.

## How to make one

1. Run the Swift app on an iPhone or in the iOS simulator. Have at least one full round (25 targets, with times),
   one round that is not finished, and one final in the library; a round with notes, weather and a range name in
   brackets ("Kongunadu (KRC)") makes the test worth more.
2. Settings → Back up all rounds. Save the file (`LIGOWSKY-backup-<date>.trapbackup.json`).
3. Copy it into this folder. The name does not matter; the ending must be `.json`. Several files are fine.

## How it is used

```sh
cd ligowsky_flutter/packages/trap_data
flutter test --tags swift-backup
```

The test restores every file into the in-memory and the drift repository, exports the library again and compares
the two files: every key of every round's document except `updatedAt` (the time of the export), and every final.
Any difference is printed with the round id and the key.

While the folder holds no `.json` file the test fails, and `ligowsky_flutter/tool/ci.sh` leaves it out and prints
that row 3 is open. With a file here, `ci.sh` runs it like every other test.

The files are real round data. Use rounds you are content to keep in the repository.
