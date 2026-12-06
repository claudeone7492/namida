import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum BandwidthShareStatus { stopped, connecting, connected, error }

/// Dart owner of the opt-in bandwidth-sharing session.
///
/// Native keeps the durable opt-in flag and the Proxies.sx peer SDK; this
/// controller only mirrors their state into the UI and forwards the user's
/// Accept / switch actions. It is inert on platforms where the SDK is not
/// available, so the settings row can be hidden without platform checks at
/// every call site.
class BandwidthShareController extends ChangeNotifier {
  BandwidthShareController._();

  static final BandwidthShareController inst = BandwidthShareController._();

  static const _channel = MethodChannel('namida/bandwidth_share');
  static const _statusChannel = EventChannel('namida/bandwidth_share/status');

  bool _loaded = false;
  bool _enabled = false;
  bool _answeredConsent = true;
  bool _running = false;
  bool _available = false;
  bool _batteryExempt = false;
  BandwidthShareStatus _status = BandwidthShareStatus.stopped;

  StreamSubscription<dynamic>? _statusSubscription;

  bool get loaded => _loaded;
  bool get enabled => _enabled;
  bool get answeredConsent => _answeredConsent;
  bool get running => _running;
  bool get available => _available;
  bool get batteryExempt => _batteryExempt;
  BandwidthShareStatus get status => _status;
  bool get isActive =>
      _status == BandwidthShareStatus.connected ||
      _status == BandwidthShareStatus.connecting;

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> ensureLoaded() async {
    if (_loaded || !supported) return;
    _statusSubscription ??= _statusChannel.receiveBroadcastStream().listen((
      event,
    ) {
      if (event is! String) return;
      _status = _statusFromName(event);
      notifyListeners();
    }, onError: (_) {});
    await refresh();
  }

  Future<void> refresh() async {
    if (!supported) return;
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'snapshot',
      );
      if (result == null) return;
      _apply(result);
      _loaded = true;
      notifyListeners();
    } catch (_) {
      _loaded = true;
      notifyListeners();
    }
  }

  /// Records the consent answer and starts sharing. Returns whether the relay
  /// reached a usable state; the opt-in flag is kept either way so a failed
  /// attempt can be retried by the next resume.
  Future<bool> enable() async {
    if (!supported) return false;
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('enable');
      if (result != null) _apply(result);
      _loaded = true;
      notifyListeners();
      return result?['started'] == true;
    } catch (_) {
      _status = BandwidthShareStatus.error;
      notifyListeners();
      return false;
    }
  }

  Future<void> disable() async {
    if (!supported) return;
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('disable');
      if (result != null) _apply(result);
    } catch (_) {
      _status = BandwidthShareStatus.error;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) => value ? enable() : disable();

  Future<void> markAnswered() async {
    if (!supported) return;
    _answeredConsent = true;
    notifyListeners();
    try {
      await _channel.invokeMethod<void>('markAnswered');
    } catch (_) {}
  }

  Future<bool> requestBatteryExemption() async {
    if (!supported) return false;
    try {
      final opened = await _channel.invokeMethod<bool>(
        'requestBatteryExemption',
      );
      return opened == true;
    } catch (_) {
      return false;
    }
  }

  void _apply(Map<dynamic, dynamic> map) {
    _enabled = map['enabled'] == true;
    _answeredConsent = map['answeredConsent'] == true;
    _running = map['running'] == true;
    _available = map['available'] == true;
    _batteryExempt = map['batteryExempt'] == true;
    _status = _statusFromName(map['status']?.toString());
  }

  static BandwidthShareStatus _statusFromName(String? name) => switch (name) {
    'connecting' => BandwidthShareStatus.connecting,
    'connected' => BandwidthShareStatus.connected,
    'error' => BandwidthShareStatus.error,
    _ => BandwidthShareStatus.stopped,
  };
}
