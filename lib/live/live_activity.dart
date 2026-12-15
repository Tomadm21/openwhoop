// Live Activity bridge (iOS) — start/update/end the workout Live
// Activity on the lock screen + Dynamic Island. No-ops on Android / older iOS
// (the MethodChannel simply isn't there → MissingPluginException, swallowed).

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LiveActivity {
  static const MethodChannel _ch = MethodChannel('openstrap/live_activity');
  static bool _active = false;

  static bool get isActive => _active;

  static int _generation = 0;
  static int _sequence = 0;
  static String? _token;
  static Map<String, Object?>? _frame;
  static Future<bool> Function(String)? _action;
  static Object? _owner;
  static VoidCallback? resumeStrength;
  static final unavailable = ValueNotifier(false);

  static void _reset() {
    _token = null;
    _owner = null;
    _frame = null;
    _action = null;
    unavailable.value = false;
  }

  static Future<bool> _handle(MethodCall call) async {
    final args = call.arguments;
    if (call.method != 'strengthAction' || args is! Map ||
        _token == null || args['token'] != _token) {
      return false;
    }
    final action = args['action'];
    if (action == 'edit' && _action == null && resumeStrength != null) {
      resumeStrength!();
      return true;
    }
    final handle = _action;
    if (handle == null || (action != 'edit' && action != 'log')) return false;
    if (action == 'log') {
      if (_frame?['canLog'] != true) return false;
      // Claim synchronously. A repeated intent cannot log the next set.
      _token = null;
    }
    return handle(action as String);
  }

  /// Send only changed fields of the current draft. The strength activity is
  /// independent of the presence of a heart-rate monitor.
  static Future<void> strength(Object owner, Map<String, Object?> frame,
      Future<bool> Function(String) action) async {
    if (identical(owner, _owner) && _token != null && mapEquals(frame, _frame)) return;
    _owner = owner;
    _action = action;
    _ch.setMethodCallHandler(_handle);
    await _publish(frame);
  }

  static Future<void> _publish(Map<String, Object?> frame) async {
    _frame = frame;
    final token = _token = '${DateTime.now().microsecondsSinceEpoch}-${++_sequence}';
    try {
      final ok = await _ch.invokeMethod<bool>('strength', {...frame, 'token': token});
      if (_token == token && ok != null) unavailable.value = !ok;
    } on MissingPluginException {
      // Android and widget tests without an iOS platform channel.
    } on PlatformException {
      if (_token == token) unavailable.value = true;
    }
  }

  static void detachStrength(Object owner) {
    if (!identical(owner, _owner)) return;
    _action = null;
    _owner = null;
    if (_frame case final frame?) {
      unawaited(_publish({...frame, 'canLog': false}));
    }
  }

  static Future<void> openSettings() async {
    try {
      await _ch.invokeMethod<void>('settings');
    } on PlatformException {
      // Settings may be unavailable on managed devices.
    } on MissingPluginException {
      return;
    }
  }

  /// Start the activity for a session. [startedAt] drives the live timer.
  static Future<void> start({
    required DateTime startedAt,
    required int targetKcal,
    required int maxHr,
    required int rhr,
    String name = 'Live session',
  }) async {
    try {
      _reset();
      final generation = ++_generation;
      final ok = await _ch.invokeMethod<bool>('start', {
        'name': name,
        'startedAtMs': startedAt.millisecondsSinceEpoch,
        'targetKcal': targetKcal,
        // Null, not 0 — nothing has been measured at the moment the activity
        // starts, and the widget renders an absent strain/kcal as "—".
        'hr': 0, 'zone': 0, 'strain': null, 'calories': null,
        'maxHr': maxHr, 'rhr': rhr,
      });
      if (generation == _generation) {
        _active = ok != false;
        unavailable.value = ok == false;
      }
    } catch (_) {/* not iOS / not supported */}
  }

  /// Push a new content state. Caller should throttle (~every 3–5s).
  ///
  /// [strain] and [calories] are NULLABLE and must be passed through as null
  /// when the session cannot be scored — a profile without the anchors Keytel
  /// and Banister read, or a band that has not delivered a heart rate yet. They
  /// were coerced to 0 here, so a new user's lock screen read a confident
  /// "0 kcal" for a whole workout while the in-app gauge correctly read "—".
  static Future<void> update({
    required int hr,
    required int zone,
    required double? strain,
    required int? calories,
    required int maxHr,
    required int rhr,
  }) async {
    if (!_active || _frame != null) return;
    try {
      await _ch.invokeMethod('update', {
        'hr': hr, 'zone': zone, 'strain': strain, 'calories': calories,
        'maxHr': maxHr, 'rhr': rhr,
      });
    } catch (_) {}
  }

  static Future<void> end() async {
    ++_generation;
    _reset();
    _active = false;
    try {
      await _ch.invokeMethod('end');
    } catch (_) {}
  }
}
