// Port of Packages/TrapApp/Sources/TrapApp/FinalsModel.swift.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show FinalsStore, FinalsStoreSorting;
import 'package:trap_platform/trap_platform.dart' show TrapLog;

import 'app_settings.dart';

/// The Record screen's Finals mode: one final at a time, kept in its own store (never in the 25-target rounds).
/// Choosing Type → Finals on the Record screen opens it; choosing Training or Competition goes back to rounds.
///
/// The store is asynchronous here (Swift's is not): a step changes the final at once and tells the screen; the
/// write follows, one after the other. [saved] ends when everything asked so far is on disk.
class FinalsModel extends ChangeNotifier {
  FinalsModel._(this.store, this._defaults, this._final, this._active, this._list);

  /// Opens the model on [store], reopening the final that was on the Record screen.
  static Future<FinalsModel> open({required FinalsStore store, required KeyValueStore defaults}) async {
    List<FinalsRound> list;
    DisplayError? problem;
    try {
      list = await store.sorted();
    } on Object catch (e) {
      // the finals file cannot be read: the screens say so, and nothing is written over it
      list = [];
      problem = DisplayError.any(e, fallback: 'The saved finals could not be read.');
    }
    final id = defaults.string(currentKey);
    FinalsRound? saved;
    for (final f in list) {
      if (f.id == id) saved = f.copy();
    }
    return FinalsModel._(
      store,
      defaults,
      saved ?? FinalsRound.create(),
      saved != null && defaults.string(activeKey) == 'true',
      list,
    )..error = problem;
  }

  /// Key of "the Record screen shows the final".
  static const activeKey = 'finals.active';

  /// Key of the final on the Record screen.
  static const currentKey = 'finals.currentID';

  /// What the shooter reads when a final cannot be written.
  static const notSavedText = 'The final could not be saved. Free some space on the device and try again.';

  /// Where finals are kept.
  final FinalsStore store;
  final KeyValueStore _defaults;

  FinalsRound _final;
  bool _active;
  List<FinalsRound> _list;
  int _version = 0;
  Future<void> _saving = Future.value();

  /// What went wrong, as a line on the screen.
  DisplayError? error;

  /// The Record screen shows the final instead of the round.
  bool get active => _active;

  /// The final on the Record screen (Swift: `final`, a reserved word in Dart).
  FinalsRound get current => _final;

  /// Bumped on every save so lists reload.
  int get version => _version;

  /// The saved finals, newest first (Swift: `list()`).
  List<FinalsRound> get list => _list;

  /// Ends when every change asked so far is written.
  Future<void> get saved => _saving;

  // mode

  /// Type → Finals on a round: a new final with the round's range data and conditions.
  Future<void> begin(Round r, {DateTime? now}) {
    final f = FinalsRound.create(now: now)
      ..place = r.place
      ..field = r.field
      ..scheme = r.scheme
      ..sky = r.sky
      ..wind = r.wind
      ..temperature = r.temperature
      ..humidity = r.humidity
      ..shooter = r.shooter;
    f.sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter, now: now);
    _final = f;
    _active = true;
    error = null;
    return _save();
  }

  /// Type → Training or Competition: back to the round. The final stays saved.
  Future<void> leave() {
    _active = false;
    notifyListeners();
    return _defaults.set(activeKey, 'false');
  }

  /// Opens a saved final on the Record screen.
  Future<void> openFinal(FinalsRound f) {
    _final = f.copy();
    _active = true;
    return _save();
  }

  /// A fresh final with the range, field, scheme and shooter of the one on screen.
  Future<void> newFinal({DateTime? now}) {
    final f = FinalsRound.create(now: now)
      ..place = _final.place
      ..field = _final.field
      ..scheme = _final.scheme
      ..shooter = _final.shooter;
    f.sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter, now: now);
    _final = f;
    error = null;
    return _save();
  }

  // setup and entry

  /// Changes the final and saves it. A wrongly picked start can be corrected at any time: stations and directions
  /// follow from it, results stay.
  Future<void> update(void Function(FinalsRound f) change) {
    final f = _final.copy();
    change(f);
    if (f.startPosition < FinalsRound.firstStartPosition || f.startPosition > FinalsRound.lastStartPosition) {
      f.startPosition = 1;
    }
    _final = f;
    return _save();
  }

  /// Range and Field are needed, as for a round; the weather is optional.
  Future<void> start() {
    final missing = [if (SwiftText.trimSpaces(_final.place).isEmpty) 'Range', if (_final.field == null) 'Field'];
    if (missing.isNotEmpty) {
      error = DisplayError('Enter ${missing.join(', ')} before you start.');
      notifyListeners();
      return Future.value();
    }
    error = null;
    return update((f) => f.started = true);
  }

  /// Records the next target.
  Future<void> record({required bool hit}) => update((f) => f.record(hit: hit));

  /// At a stage end: go on.
  Future<void> continueFinal() => update((f) => f.continueFinal());

  /// At a stage end: out here.
  Future<void> eliminate() => update((f) => f.eliminate());

  /// After target 30: the medal.
  Future<void> finish({required bool gold}) => update((f) => f.finishFinal(gold: gold));

  /// Takes back the last step.
  Future<void> undo() => update((f) => f.undo());

  /// Removes a saved final; the one on screen is replaced by a fresh one.
  Future<void> delete(String id) {
    _list = [
      for (final f in _list)
        if (f.id != id) f,
    ];
    if (_final.id == id) {
      _final = FinalsRound.create();
      _active = false;
    }
    _version += 1;
    notifyListeners();
    return _saving = _saving.then((_) async {
      try {
        await store.delete(id);
      } on Object {
        // the list on screen is read again from the store
      }
      await _reload();
    });
  }

  /// Settings → Erase all data: every saved final goes, and the Record screen is back on rounds with a fresh final
  /// behind it. Throws when the store cannot delete.
  Future<void> eraseAll() {
    _list = [];
    _final = FinalsRound.create();
    _active = false;
    error = null;
    _version += 1;
    notifyListeners();
    final done = _saving.then((_) async {
      for (final f in await store.all()) {
        await store.delete(f.id);
      }
      await _defaults.set(currentKey, null);
      await _defaults.set(activeKey, null);
    });
    _saving = done.then((_) {}, onError: (Object _) {});
    return done;
  }

  /// Reads the list again (after an import wrote finals into the store).
  Future<void> reload() => _saving = _saving.then((_) => _reload());

  Future<void> _reload() async {
    try {
      _list = await store.sorted();
    } on Object {
      return;
    }
    _version += 1;
    notifyListeners();
  }

  Future<void> _save() {
    final f = _final.copy();
    final active = _active;
    // the list shows the change at once
    _list = stableSorted([
      f,
      for (final other in _list)
        if (other.id != f.id) other,
    ], (a, b) => a.createdAt.compareTo(b.createdAt) > 0);
    _version += 1;
    notifyListeners();
    return _saving = _saving.then((_) async {
      try {
        await store.save(f);
        await _defaults.set(currentKey, f.id);
        await _defaults.set(activeKey, active ? 'true' : 'false');
      } on Object catch (e) {
        TrapLog.data.error('final not saved', public: {'error': e.runtimeType});
        error = const DisplayError(notSavedText);
        notifyListeners();
      }
    });
  }
}
