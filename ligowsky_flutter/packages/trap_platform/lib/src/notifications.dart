// Port of Packages/TrapPlatform/Sources/TrapPlatform/LocalNotifications.swift (ADR-011): local notifications only.
//
// Android differs in two places (owner's decisions, 20 Nov 2026):
// - the permission (POST_NOTIFICATIONS, Android 13 and later) cannot be asked while the app goes to the background,
//   where iOS asks. It is asked at the first target of a round with the reminder on; [scheduleUnfinishedRound] never
//   asks, it only schedules when the reminder is already allowed;
// - the reminder is an `AlarmManager.setAndAllowWhileIdle` alarm (no alarm permission; owner's decision, 20 Nov
//   2026): it comes 20 to 35 minutes after the shooter leaves, also while the phone dozes, and is lost if the phone
//   restarts.

import 'package:flutter/services.dart';

import 'channels.dart';

/// Whether the app may post notifications (Swift: `UNAuthorizationStatus`).
enum NotificationPermission {
  /// Never asked (Android 13 and later only).
  notDetermined,

  /// Refused, or notifications are off for the app.
  denied,

  /// Allowed.
  authorized,
}

/// The one use case: the shooter leaves the app mid-round and does not come back. A quiet reminder after a delay
/// says which session is unfinished. A refusal is final: the app keeps working exactly the same without it.
abstract interface class LocalNotifying {
  /// Allowed, refused or never asked.
  Future<NotificationPermission> authorizationStatus();

  /// Asks once if never asked. Returns whether notifications are allowed.
  Future<bool> requestAuthorizationIfNeeded();

  /// Schedules the reminder for round [id] after [after], if reminders are allowed. Never asks.
  Future<void> scheduleUnfinishedRound({
    required String id,
    required String sessionId,
    required int targetsLeft,
    Duration after = LocalNotifier.defaultDelay,
  });

  /// Removes the reminder of round [id], scheduled or shown.
  Future<void> cancelUnfinishedRound(String id);

  /// Removes every reminder.
  Future<void> cancelAll();
}

/// The phone's notifications through the `ligowsky/platform` channel: Kotlin `NotificationManager` with a quiet
/// channel ("Round reminders", low importance) and an `AlarmManager` alarm.
final class LocalNotifier implements LocalNotifying {
  /// The caller.
  const LocalNotifier();

  /// Prefix of a reminder's id.
  static const unfinishedPrefix = 'unfinished-round-';

  /// Default delay before the reminder: 20 minutes.
  static const defaultDelay = Duration(minutes: 20);

  /// "20261022-0930-MT has 1 target left. Open LIGOWSKY LAB to finish or close it."
  static String body({required String sessionId, required int targetsLeft}) =>
      '${sessionId.isEmpty ? 'Your round' : sessionId} has $targetsLeft ${targetsLeft == 1 ? 'target' : 'targets'} '
      'left. Open LIGOWSKY LAB to finish or close it.';

  static NotificationPermission _status(Object? s) => switch (s) {
    'authorized' => NotificationPermission.authorized,
    'notDetermined' => NotificationPermission.notDetermined,
    _ => NotificationPermission.denied,
  };

  @override
  Future<NotificationPermission> authorizationStatus() async {
    try {
      return _status(await PlatformChannels.methods.invokeMethod<String>('notificationStatus'));
    } on PlatformException {
      return NotificationPermission.denied;
    } on MissingPluginException {
      return NotificationPermission.denied;
    }
  }

  @override
  Future<bool> requestAuthorizationIfNeeded() async {
    switch (await authorizationStatus()) {
      case NotificationPermission.authorized:
        return true;
      case NotificationPermission.denied:
        return false;
      case NotificationPermission.notDetermined:
        try {
          return await PlatformChannels.methods.invokeMethod<bool>('requestNotifications') ?? false;
        } on PlatformException {
          return false;
        }
    }
  }

  @override
  Future<void> scheduleUnfinishedRound({
    required String id,
    required String sessionId,
    required int targetsLeft,
    Duration after = defaultDelay,
  }) async {
    if (targetsLeft <= 0) return;
    if (await authorizationStatus() != NotificationPermission.authorized) return;
    try {
      await PlatformChannels.methods.invokeMethod<void>('scheduleReminder', {
        'id': unfinishedPrefix + id,
        'title': 'Round not finished',
        'body': body(sessionId: sessionId, targetsLeft: targetsLeft),
        // at least a minute, as in Swift
        'afterMs': after.inMilliseconds < 60000 ? 60000 : after.inMilliseconds,
      });
    } on PlatformException {
      // no reminder; the round is saved either way
    }
  }

  @override
  Future<void> cancelUnfinishedRound(String id) async {
    try {
      await PlatformChannels.methods.invokeMethod<void>('cancelReminder', {'id': unfinishedPrefix + id});
    } on PlatformException {
      // nothing scheduled
    } on MissingPluginException {
      // a host without the plugin
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await PlatformChannels.methods.invokeMethod<void>('cancelAllReminders');
    } on PlatformException {
      // nothing scheduled
    } on MissingPluginException {
      // a host without the plugin
    }
  }
}

/// Does nothing. For tests, demo mode, and when the shooter turned reminders off in Settings.
final class SilentNotifier implements LocalNotifying {
  /// The silent one.
  const SilentNotifier();

  @override
  Future<NotificationPermission> authorizationStatus() async => NotificationPermission.denied;

  @override
  Future<bool> requestAuthorizationIfNeeded() async => false;

  @override
  Future<void> scheduleUnfinishedRound({
    required String id,
    required String sessionId,
    required int targetsLeft,
    Duration after = LocalNotifier.defaultDelay,
  }) async {}

  @override
  Future<void> cancelUnfinishedRound(String id) async {}

  @override
  Future<void> cancelAll() async {}
}

/// Keeps what was asked instead of posting: tests.
final class RecordingNotifier implements LocalNotifying {
  /// Starts with [permission].
  RecordingNotifier({this.permission = NotificationPermission.notDetermined, this.answer = true});

  /// The permission now.
  NotificationPermission permission;

  /// What the shooter answers when asked.
  bool answer;

  /// How often the permission was asked.
  int asked = 0;

  /// Scheduled reminders by round id: (session id, targets left, delay).
  final scheduled = <String, ({String sessionId, int targetsLeft, Duration after})>{};

  /// Every cancel, in order.
  final cancelled = <String>[];

  @override
  Future<NotificationPermission> authorizationStatus() async => permission;

  @override
  Future<bool> requestAuthorizationIfNeeded() async {
    if (permission == NotificationPermission.notDetermined) {
      asked += 1;
      permission = answer ? NotificationPermission.authorized : NotificationPermission.denied;
    }
    return permission == NotificationPermission.authorized;
  }

  @override
  Future<void> scheduleUnfinishedRound({
    required String id,
    required String sessionId,
    required int targetsLeft,
    Duration after = LocalNotifier.defaultDelay,
  }) async {
    if (targetsLeft <= 0 || permission != NotificationPermission.authorized) return;
    scheduled[id] = (sessionId: sessionId, targetsLeft: targetsLeft, after: after);
  }

  @override
  Future<void> cancelUnfinishedRound(String id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelled.add('*');
    scheduled.clear();
  }
}
