import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../data/report_location.dart';
import 'location_picker.dart';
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
  final _location = ReportLocation();
  bool _expanded = false, _ready = false;
  final _picker = ImagePicker();

  DateTime _incidentAt = DateTime.now();
  final List<XFile> _photos = [];
  Timer? _draftDebounce;

  @override
  void initState() {
    super.initState();
    _descCtrl.addListener(_scheduleDraftSave);
    _location.addListener(_scheduleDraftSave);
    _checkDraftAndLocation();
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _descCtrl.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _checkDraftAndLocation() async {
    AccidentDraft? draft;
    try {
      draft = await ref
          .read(accidentDraftDbProvider)
          .loadDraft(widget.customerId)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved draft unavailable.')),
        );
      }
    }
    if (!mounted) return;
    final saved = draft;
    if (saved != null) {
      final restore = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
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
      if (restore == null && mounted) {
        Navigator.of(context).pop();
        return;
      }
      if (restore == true && mounted) {
        setState(() {
          _descCtrl.text = saved.description;
          _incidentAt = DateTime.tryParse(saved.incidentAt) ?? DateTime.now();
          _location.select(LatLng(saved.lat, saved.lng), PinSource.draft);
          _photos
            ..clear()
            ..addAll(saved.photoPaths.map(XFile.new));
        });
      } else if (restore == false && mounted) {
        try {
          await ref
              .read(accidentDraftDbProvider)
              .deleteDraft(widget.customerId)
              .timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
    }
    if (!mounted) return;
    setState(() => _ready = true);
    await _location.locate();
  }

  void _scheduleDraftSave() {
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 500), () {
      final pin = _location.pin;
      // Opening the screen alone should never create a draft.
      if (_location.source == PinSource.gps &&
          !_location.confirmed &&
          _descCtrl.text.trim().isEmpty &&
          _photos.isEmpty) {
        return;
      }
      if (!mounted ||
          pin == null ||
          ref.read(accidentControllerProvider).isLoading) {
        return;
      }
      ref
          .read(accidentDraftDbProvider)
          .saveDraft(
            AccidentDraft(
              customerId: widget.customerId,
              description: _descCtrl.text,
              incidentAt: _incidentAt.toIso8601String(),
              lat: pin.latitude,
              lng: pin.longitude,
              photoPaths: _photos.map((e) => e.path).toList(),
              updatedAt: DateTime.now().toIso8601String(),
            ),
          )
          .catchError((Object error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Could not save the draft on this device.'),
                ),
              );
            }
          });
    });
  }

  Future<void> _pickPhotos() async {
    final remaining = 4 - _photos.length;
    if (remaining <= 0) return;
    final picked = await _picker.pickMultiImage(imageQuality: 80);
    if (!mounted || picked.isEmpty) return;
    setState(() {
      _photos.addAll(picked.take(remaining));
    });
    _scheduleDraftSave();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final selected = _location.submission;
    if (selected == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Confirm the accident location first.')),
      );
      return;
    }
    _draftDebounce?.cancel();
    final id = await ref
        .read(accidentControllerProvider.notifier)
        .createAccident(
          customerId: widget.customerId,
          description: _descCtrl.text,
          incidentAt: _incidentAt.toIso8601String(),
          lat: selected.lat,
          lng: selected.lng,
          address: selected.address,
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
      appBar: AppBar(
        title: Text(_expanded ? 'Accident location' : 'Report Accident'),
        leading: _expanded
            ? BackButton(onPressed: () => setState(() => _expanded = false))
            : null,
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : PopScope(
              canPop: !_expanded,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) setState(() => _expanded = false);
              },
              child: AbsorbPointer(
                absorbing: isLoading,
                child: SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: _expanded ? double.infinity : 560,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LocationPicker(
                              model: _location,
                              expanded: _expanded,
                              expand: () =>
                                  setState(() => _expanded = !_expanded),
                            ),
                            if (!_expanded) ...[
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
                                    final date = await showDatePicker(
                                      context: context,
                                      initialDate: _incidentAt,
                                      firstDate: DateTime(2020),
                                      lastDate: DateTime.now().add(
                                        const Duration(days: 1),
                                      ),
                                    );
                                    if (date == null || !context.mounted) {
                                      return;
                                    }
                                    final time = await showTimePicker(
                                      context: context,
                                      initialTime: TimeOfDay.fromDateTime(
                                        _incidentAt,
                                      ),
                                    );
                                    if (!mounted || time == null) return;
                                    setState(() {
                                      _incidentAt = DateTime(
                                        date.year,
                                        date.month,
                                        date.day,
                                        time.hour,
                                        time.minute,
                                      );
                                    });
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
                                  hintText:
                                      'Describe the accident and damage...',
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().length < 5)
                                    ? 'Please describe the accident'
                                    : null,
                              ),
                              const SizedBox(height: 14),
                              OutlinedButton.icon(
                                onPressed: _photos.length >= 4
                                    ? null
                                    : _pickPhotos,
                                icon: const Icon(Icons.add_a_photo_outlined),
                                label: Text(
                                  'Accident Photos (${_photos.length}/4)',
                                ),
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
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 20),
                              FilledButton(
                                onPressed: isLoading ? null : _submit,
                                child: isLoading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Submit Accident Report'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
