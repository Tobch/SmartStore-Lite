import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Tracks whether the device can reach Firebase. It checks with a DNS
/// lookup every [interval]; when the connection comes back, [onReconnect]
/// is called so the pending-changes queue is uploaded automatically.
class ConnectivityService extends ChangeNotifier {
  ConnectivityService({
    this.interval = const Duration(seconds: 15),
    this.host = 'firestore.googleapis.com',
  });

  final Duration interval;
  final String host;

  bool _isOnline = true;
  bool _started = false;
  Timer? _timer;
  Future<void> Function()? onReconnect;

  bool get isOnline => _isOnline;

  void start() {
    if (_started) return;
    _started = true;
    checkNow();
    _timer = Timer.periodic(interval, (_) => checkNow());
  }

  Future<bool> checkNow() async {
    bool online;
    try {
      final result = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
      online = result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      online = false;
    }

    if (online != _isOnline) {
      final cameBack = online && !_isOnline;
      _isOnline = online;
      notifyListeners();
      if (cameBack && onReconnect != null) {
        unawaited(onReconnect!());
      }
    }
    return online;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
