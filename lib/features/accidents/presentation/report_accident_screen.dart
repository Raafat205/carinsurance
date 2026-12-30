import 'dart:async';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../tracking/presentation/navigation_map_style.dart';
import '../data/accident_draft_db.dart';
import 'accident_providers.dart';

class ReportAccidentScreen extends ConsumerStatefulWidget {
  const ReportAccidentScreen({super.key, required this.customerId});

  final String customerId;

  @override
  ConsumerState<ReportAccidentScreen> createState() =>
      _ReportAccidentScreenState();
}

class _ReportAccidentScreenState extends ConsumerState<ReportAccidentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  final _mapController = MapController();
  final _picker = ImagePicker();

  DateTime _incidentAt = DateTime.now();
  LatLng _pin = const LatLng(20, 0);
  bool _locationSelected = false;
  bool _gettingLocation = false;
  int _locationRequest = 0;
  String _address = '';
  String? _locationWarning;
  final List<XFile> _photos = [];
  Timer? _draftDebounce;

  @override
  void initState() {
    super.initState();
    _descCtrl.addListener(_scheduleDraftSave);
    _checkDraftAndLocation();
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _descCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _checkDraftAndLocation() async {
    final draft = await ref
        .read(accidentDraftDbProvider)
        .loadDraft(widget.customerId);
    if (draft != null && mounted) {
      final restore = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore Saved Draft?'),
          content: const Text(
            'You have an unsaved accident report draft. Would you like to restore it?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Discard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (restore == true && mounted) {
        setState(() {
          _descCtrl.text = draft.description;
          _incidentAt = DateTime.tryParse(draft.incidentAt) ?? DateTime.now();
          _pin = LatLng(draft.lat, draft.lng);
          _locationSelected = true;
          _photos
            ..clear()
            ..addAll(draft.photoPaths.map(XFile.new));
        });
        _mapController.move(_pin, 15);
        return;
      } else if (mounted) {
        await ref.read(accidentDraftDbProvider).deleteDraft(widget.customerId);
      }
    }
    await _useCurrentLocation();
  }

  Future<void> _useCurrentLocation() async {
    final request = ++_locationRequest;
    if (!mounted) return;
    setState(() => _gettingLocation = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted || request != _locationRequest) return;
        setState(() {
          _locationWarning =
              'GPS is switched off. Tap the map to set your pin.';
        });
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted || request != _locationRequest) return;
        setState(() {
          _locationWarning = 'Location permission denied. Tap the map to adjust the pin manually.';
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted || request != _locationRequest) return;
      final nextPin = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _pin = nextPin;
        _locationSelected = true;
        _address = '';
        _locationWarning = null;
      });
      _mapController.move(nextPin, 15);
      await _reverseGeocode(nextPin);
      _scheduleDraftSave();
    } catch (_) {
      if (!mounted || request != _locationRequest) return;
      setState(() {
        _locationWarning = 'Could not fetch GPS. Tap the map to set location.';
      });
    } finally {
      if (mounted && request == _locationRequest) {
        setState(() => _gettingLocation = false);
      }
    }
  }

  Future<void> _reverseGeocode(LatLng point) async {
    try {
      final marks = await Geocoding().placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );
      if (marks.isNotEmpty && mounted && _pin == point) {
        final m = marks.first;
        final parts = [
          m.street,
          m.subLocality,
          m.locality,
        ].whereType<String>().where((e) => e.trim().isNotEmpty).join(', ');
        setState(() => _address = parts);
      }
    } catch (_) {
      // Geocoding is best-effort.
    }
  }

  void _scheduleDraftSave() {
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || !_locationSelected) return;
      ref
          .read(accidentDraftDbProvider)
          .saveDraft(
            AccidentDraft(
              customerId: widget.customerId,
              description: _descCtrl.text,
              incidentAt: _incidentAt.toIso8601String(),
              lat: _pin.latitude,
              lng: _pin.longitude,
              photoPaths: _photos.map((e) => e.path).toList(),
              updatedAt: DateTime.now().toIso8601String(),
            ),
          );
    });
  }

  Future<void> _pickPhotos() async {
    final remaining = 4 - _photos.length;
    if (remaining <= 0) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    var picked = <XFile>[];
    try {
      if (source == ImageSource.camera) {
        final photo = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 80,
        );
        if (photo != null) picked = [photo];
      } else {
        final status = await Permission.photos.request();
        if (!mounted) return;
        if (!status.isGranted && !status.isLimited) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Photo access is required to choose a photo.'),
              action: status.isPermanentlyDenied
                  ? SnackBarAction(label: 'Settings', onPressed: openAppSettings)
                  : null,
            ),
          );
          return;
        }
        picked = await _picker.pickMultiImage(imageQuality: 80);
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'camera_access_denied'
                ? 'Camera permission is required to take a photo.'
                : 'Could not open photos. Please try again.',
          ),
        ),
      );
      return;
    }
    if (picked.isEmpty || !mounted) return;

    setState(() {
      _photos.addAll(picked.take(remaining));
    });
    _scheduleDraftSave();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_locationSelected || _gettingLocation) {
      setState(
        () => _locationWarning =
            'Use GPS or tap the map to choose the accident location.',
      );
      return;
    }
    if (_photos.isEmpty) {
      final sendAnyway = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('No photos added'),
          content: const Text(
            'Photos help the company review your claim faster. Submit without photos?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Add Photos'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit Anyway'),
            ),
          ],
        ),
      );
      if (sendAnyway != true || !mounted) return;
    }
    final id = await ref
        .read(accidentControllerProvider.notifier)
        .createAccident(
          customerId: widget.customerId,
          description: _descCtrl.text,
          incidentAt: _incidentAt.toUtc().toIso8601String(),
          lat: _pin.latitude,
          lng: _pin.longitude,
          address: _address,
          photos: _photos,
        );
    if (id != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Accident report submitted.')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accidentControllerProvider);
    final isLoading = state.isLoading;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Report Accident')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Tap map to adjust accident pin',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      height: 220,
                      child: Stack(
                        children: [
                          FlutterMap(
                            mapController: _mapController,
                            options: MapOptions(
                              initialCenter: _pin,
                              initialZoom: _locationSelected ? 15 : 2,
                              onTap: (_, point) {
                                _locationRequest++;
                                setState(() {
                                  _pin = point;
                                  _locationSelected = true;
                                  _gettingLocation = false;
                                  _locationWarning = null;
                                  _address = '';
                                });
                                _reverseGeocode(point);
                                _scheduleDraftSave();
                              },
                            ),
                            children: [
                              NavigationMapLayer(
                                children: [
                                  MarkerLayer(
                                    markers: [
                                      if (_locationSelected)
                                        Marker(
                                          point: _pin,
                                          width: 40,
                                          height: 40,
                                          child: const Icon(
                                            Icons.location_pin,
                                            color: Colors.red,
                                            size: 40,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              Align(
                                alignment: Alignment.bottomRight,
                                child: const NavigationMapAttribution(),
                              ),
                            ],
                          ),
                          Positioned(
                            right: 8,
                            top: 8,
                            child: FloatingActionButton.small(
                              heroTag: 'gps_btn',
                              onPressed: _gettingLocation
                                  ? null
                                  : _useCurrentLocation,
                              child: _gettingLocation
                                  ? const CircularProgressIndicator()
                                  : const Icon(Icons.my_location),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_locationWarning != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _locationWarning!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  if (_address.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Detected: $_address',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.access_time),
                    title: const Text('Incident Date & Time'),
                    subtitle: Text(
                      '${_incidentAt.year}-${_incidentAt.month.toString().padLeft(2, '0')}-${_incidentAt.day.toString().padLeft(2, '0')} '
                      '${_incidentAt.hour.toString().padLeft(2, '0')}:${_incidentAt.minute.toString().padLeft(2, '0')}',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final now = DateTime.now();
                        final date = await showDatePicker(
                          context: context,
                          initialDate: _incidentAt.isAfter(now)
                              ? now
                              : _incidentAt,
                          firstDate: DateTime(2020),
                          lastDate: now,
                        );
                        if (date == null || !context.mounted) return;
                        final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.fromDateTime(_incidentAt),
                        );
                        if (time == null || !context.mounted) return;
                        final selected = DateTime(
                          date.year,
                          date.month,
                          date.day,
                          time.hour,
                          time.minute,
                        );
                        if (selected.isAfter(DateTime.now())) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Incident time cannot be in the future.',
                              ),
                            ),
                          );
                          return;
                        }
                        setState(() => _incidentAt = selected);
                        _scheduleDraftSave();
                      },
                      child: const Text('Change'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _descCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'What happened?',
                      hintText: 'Describe the accident and damage...',
                    ),
                    validator: (v) => (v == null || v.trim().length < 5)
                        ? 'Please describe the accident'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _photos.length >= 4 ? null : _pickPhotos,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text('Accident Photos (${_photos.length}/4)'),
                  ),
                  if (_photos.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: List.generate(_photos.length, (i) {
                        return Chip(
                          label: Text('Photo ${i + 1}'),
                          onDeleted: () {
                            setState(() => _photos.removeAt(i));
                            _scheduleDraftSave();
                          },
                        );
                      }),
                    ),
                  ],
                  if (state.hasError) ...[
                    const SizedBox(height: 12),
                    Text(
                      mapErrorToMessage(state.error!),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: isLoading ? null : _submit,
                    child: isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Submit Accident Report'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
