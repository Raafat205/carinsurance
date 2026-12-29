import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

@pragma('vm:entry-point')
void truckLocationTaskCallback() {
  FlutterForegroundTask.setTaskHandler(_TruckLocationTaskHandler());
}

class _TruckLocationTaskHandler extends TaskHandler {
  String? _accidentId;
  String? _truckId;
  Position? _lastSent;
  DateTime? _lastSentAt;
  bool _publishing = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      // Already initialized in this isolate or missing config.
    }
    _accidentId = await FlutterForegroundTask.getData<String>(
      key: 'accidentId',
    );
    _truckId = await FlutterForegroundTask.getData<String>(key: 'truckId');
    await _publishLocation();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_publishLocation());
  }

  Future<void> _publishLocation() async {
    final accidentId = _accidentId;
    final truckId = _truckId;
    if (accidentId == null || truckId == null || _publishing) return;
    _publishing = true;

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (_lastSent != null) {
        final moved = Geolocator.distanceBetween(
          _lastSent!.latitude,
          _lastSent!.longitude,
          pos.latitude,
          pos.longitude,
        );
        final heartbeatDue =
            _lastSentAt == null ||
            DateTime.now().difference(_lastSentAt!) >=
                const Duration(seconds: 30);
        if (moved < 5 && !heartbeatDue) return;
      }

      await FirebaseFirestore.instance
          .collection('liveLocations')
          .doc(accidentId)
          .set({
            'truckId': truckId,
            'lat': pos.latitude,
            'lng': pos.longitude,
            'heading': pos.heading,
            'updatedAt': FieldValue.serverTimestamp(),
          });
      _lastSent = pos;
      _lastSentAt = DateTime.now();
    } catch (error) {
      debugPrint('Truck location publishing failed: $error');
    } finally {
      _publishing = false;
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class TruckLocationService {
  static bool _initialized = false;

  static void init() {
    if (_initialized) return;
    _initialized = true;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'truck_live_tracking',
        channelName: 'Tow Truck Live Tracking',
        channelDescription:
            'Shares tow truck GPS location during active roadside jobs.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  static Future<String?> startSharing({
    required String accidentId,
    required String truckId,
  }) async {
    try {
      return await _startSharing(accidentId: accidentId, truckId: truckId);
    } catch (error) {
      debugPrint('Could not start truck GPS sharing: $error');
      return 'Could not start GPS sharing. Check location permissions and try again.';
    }
  }

  static Future<String?> _startSharing({
    required String accidentId,
    required String truckId,
  }) async {
    init();

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return 'GPS is switched off. Enable location services to share live position.';
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return 'Location permission denied. Live tracking cannot start.';
    }

    await FlutterForegroundTask.requestNotificationPermission();
    await FlutterForegroundTask.saveData(key: 'accidentId', value: accidentId);
    await FlutterForegroundTask.saveData(key: 'truckId', value: truckId);

    final ServiceRequestResult result;
    if (await FlutterForegroundTask.isRunningService) {
      result = await FlutterForegroundTask.restartService();
    } else {
      result = await FlutterForegroundTask.startService(
        serviceId: 4041,
        notificationTitle: 'Cairo Auto Shield — Active Tow',
        notificationText: 'Sharing live tow truck location...',
        callback: truckLocationTaskCallback,
      );
    }
    if (result is ServiceRequestFailure) {
      return 'Could not start GPS sharing. Check location permissions and try again.';
    }
    return null;
  }

  static Future<void> stopSharing() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
