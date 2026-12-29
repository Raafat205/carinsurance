import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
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

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      // Already initialized in this isolate or missing config.
    }
    _accidentId = await FlutterForegroundTask.getData<String>(key: 'accidentId');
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
    if (accidentId == null || truckId == null) return;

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
        if (moved < 5) return;
      }
      _lastSent = pos;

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
    } catch (_) {
      // Keep service alive; next tick retries.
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

    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.restartService();
    } else {
      await FlutterForegroundTask.startService(
        serviceId: 4041,
        notificationTitle: 'Cairo Auto Shield — Active Tow',
        notificationText: 'Sharing live tow truck location...',
        callback: truckLocationTaskCallback,
      );
    }
    return null;
  }

  static Future<void> stopSharing() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
