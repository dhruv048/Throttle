import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../providers/core.dart';
import '../providers/rider.dart';
import '../pro/pro.dart';
import '../pro/upgrade.dart';
import '../theme.dart';
import 'bike_photo.dart';
import 'photo_picker.dart';
import 'ui.dart';

/// Add a bike, or edit one when [bike] is given. Returns true if saved.
Future<bool> showBikeFormSheet(
  BuildContext context, {
  BikeRecord? bike,
  bool defaultPrimary = false,
}) async {
  // Throttle Pro: a free garage holds one vehicle.
  if (bike == null) {
    final container = ProviderScope.containerOf(context, listen: false);
    final have = container.read(myBikesProvider).value?.length ?? 0;
    if (have >= Pro.freeVehicles && !container.read(isProProvider)) {
      await showUpgradeSheet(context, ProFeature.garage);
      return false;
    }
  }
  if (!context.mounted) return false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _BikeForm(bike: bike, defaultPrimary: defaultPrimary),
  );
  return saved == true;
}

class _BikeForm extends ConsumerStatefulWidget {
  const _BikeForm({this.bike, required this.defaultPrimary});

  final BikeRecord? bike;
  final bool defaultPrimary;

  @override
  ConsumerState<_BikeForm> createState() => _BikeFormState();
}

class _BikeFormState extends ConsumerState<_BikeForm> {
  late final _name = TextEditingController(text: widget.bike?.name ?? '');
  late final _year =
      TextEditingController(text: widget.bike?.year?.toString() ?? '');
  late final _make = TextEditingController(text: widget.bike?.make ?? '');
  late final _model = TextEditingController(text: widget.bike?.model ?? '');
  late bool _primary = widget.bike?.isPrimary ?? widget.defaultPrimary;

  /// A motorcycle or a car; a new one starts as what the rider has already.
  late VehicleKind _kind = widget.bike?.kind ??
      (ref.read(myBikesProvider).value?.firstOrNull?.kind ?? VehicleKind.bike);
  String get _noun => _kind.noun;
  PickedPhoto? _photo;
  bool _removePhoto = false;
  bool _saving = false;

  bool get _editing => widget.bike != null;

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    _make.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final photo = await pickPhoto(context,
        title: _kind == VehicleKind.car ? 'Car photo' : 'Bike photo',
        cropAspect: BikePhoto.aspectRatio);
    if (photo != null) {
      setState(() {
        _photo = photo;
        _removePhoto = false;
      });
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    final uid = ref.read(currentUserIdProvider);
    if (uid == null) return;
    String? optional(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();

    setState(() => _saving = true);
    final repo = ref.read(bikeRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      var bike = _editing
          ? await repo.update(
              widget.bike!.id,
              name: name,
              year: int.tryParse(_year.text.trim()),
              make: optional(_make),
              model: optional(_model),
              isPrimary: _primary,
              kind: _kind,
            )
          : await repo.create(
              userId: uid,
              name: name,
              year: int.tryParse(_year.text.trim()),
              make: optional(_make),
              model: optional(_model),
              isPrimary: _primary,
              kind: _kind,
            );
      try {
        if (_photo != null) {
          bike = await repo.setPhoto(bike, _photo!.file);
        } else if (_removePhoto && bike.photoUrl != null) {
          bike = await repo.removePhoto(bike);
        }
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text('Saved, but the photo didn\'t upload: $e')),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
          SnackBar(content: Text('Couldn\'t save your $_noun: $e')));
    }
  }

  Future<void> _delete() async {
    final bike = widget.bike!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${bike.name}?'),
        content: const Text(
          'It leaves your garage. Your rides on it are kept, but no longer '
          'count toward any vehicle.',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child:
                const Text('Delete', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(bikeRepositoryProvider).delete(bike);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
          SnackBar(content: Text('Couldn\'t delete your $_noun: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingUrl = _removePhoto ? null : widget.bike?.photoUrl;
    final hasPhoto = _photo != null || existingUrl != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LabelMono('Garage'),
            const SizedBox(height: 4),
            Text(_editing ? 'Edit $_noun' : 'Add $_noun',
                style: displayStyle(size: 24)),
            const SizedBox(height: 16),
            SegmentedPills<VehicleKind>(
              options: VehicleKind.values,
              value: _kind,
              onChanged: (k) => setState(() => _kind = k),
              label: (k) => k.label,
              icon: (k) => k.icon,
            ),
            const SizedBox(height: 16),
            Center(
              child: GestureDetector(
                onTap: _saving ? null : _pickPhoto,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: 180,
                    child: AspectRatio(
                      aspectRatio: BikePhoto.aspectRatio,
                      child: Container(
                        color: AppColors.panel,
                        child: _photo != null
                            ? BikePhoto(
                                bytes: Uint8List.fromList(_photo!.bytes))
                            : existingUrl != null
                                ? BikePhoto(url: existingUrl)
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.add_a_photo_outlined,
                                          color: AppColors.mutedForeground),
                                      const SizedBox(height: 6),
                                      Text('Add a photo\nof your $_noun',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                              fontSize: 13,
                                              color:
                                                  AppColors.mutedForeground)),
                                    ],
                                  ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (hasPhoto)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: _saving ? null : _pickPhoto,
                    child: const Text('Change photo'),
                  ),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _photo = null;
                              _removePhoto = true;
                            }),
                    child: const Text('Remove',
                        style: TextStyle(color: AppColors.mutedForeground)),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              autofocus: !_editing,
              textCapitalization: TextCapitalization.words,
              inputFormatters: const [CapitalizeFirstFormatter()],
              decoration: InputDecoration(
                labelText: _kind == VehicleKind.car
                    ? 'Car name *'
                    : 'Motorcycle name *',
                hintText: _kind == VehicleKind.car
                    ? 'Toyota GR86'
                    : 'Ducati Scrambler',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _year,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                        labelText: 'Year', hintText: '2023'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _make,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: const [CapitalizeFirstFormatter()],
                    decoration: InputDecoration(
                        labelText: 'Make',
                        hintText:
                            _kind == VehicleKind.car ? 'Toyota' : 'Ducati'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _model,
              textCapitalization: TextCapitalization.words,
              inputFormatters: const [CapitalizeFirstFormatter()],
              decoration: InputDecoration(
                  labelText: 'Model',
                  hintText: _kind == VehicleKind.car ? 'GR86' : 'Icon Dark'),
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Primary vehicle'),
              value: _primary,
              onChanged: (v) => setState(() => _primary = v),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text('SAVE ${_noun.toUpperCase()}',
                        style: displayStyle(size: 18, color: Colors.white)),
              ),
            ),
            if (_editing) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: _saving ? null : _delete,
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: AppColors.danger),
                  label: Text('Delete $_noun',
                      style: TextStyle(color: AppColors.danger)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
