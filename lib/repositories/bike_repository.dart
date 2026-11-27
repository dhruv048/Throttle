import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../services/data_changes.dart';
import '../services/kept_rows.dart';

class BikeRepository {
  BikeRepository({
    required SupabaseClient client,
    required DataChanges changes,
    KeptRows? kept,
  })  : _client = client,
        _changes = changes,
        _kept = kept;

  final SupabaseClient _client;
  final DataChanges _changes;
  final KeptRows? _kept;

  static const photoBucket = 'bike-photos';

  Future<List<BikeRecord>> listForUser(String userId) async {
    final rows = await _client
        .from('bikes')
        .select()
        .eq('user_id', userId)
        .order('is_primary', ascending: false)
        .order('created_at');
    if (userId == _client.auth.currentUser?.id) {
      _kept?.write(userId, 'bikes', rows);
    }
    return _decodeBikes(rows as List);
  }

  /// The rider's own bikes as last loaded; null if none are kept.
  Future<List<BikeRecord>?> keptForUser(String userId) async {
    final rows = await _kept?.read(userId, 'bikes');
    return rows is List ? _decodeBikes(rows) : null;
  }

  static List<BikeRecord> _decodeBikes(List rows) => rows
      .map((e) => BikeRecord.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();

  Future<BikeRecord> create({
    required String userId,
    required String name,
    String? make,
    String? model,
    int? year,
    double odometerKm = 0,
    bool isPrimary = false,
    VehicleKind kind = VehicleKind.bike,
  }) async {
    final row = await _client
        .from('bikes')
        .insert({
          if (kind != VehicleKind.bike) 'kind': kind.dbValue,
          'user_id': userId,
          'name': name,
          'make': make,
          'model': model,
          'year': year,
          'odometer_km': odometerKm,
          'is_primary': isPrimary,
        })
        .select()
        .single();
    _changes.bikes();
    return BikeRecord.fromJson(Map<String, dynamic>.from(row));
  }

  /// Updates the given fields. Pass [clearPhoto] to remove the photo URL.
  Future<BikeRecord> update(
    String id, {
    String? name,
    String? make,
    String? model,
    int? year,
    bool? isPrimary,
    String? photoUrl,
    bool clearPhoto = false,
    VehicleKind? kind,
  }) async {
    final row = await _client
        .from('bikes')
        .update({
          if (name != null) 'name': name,
          if (make != null) 'make': make,
          if (model != null) 'model': model,
          if (year != null) 'year': year,
          if (isPrimary != null) 'is_primary': isPrimary,
          if (kind != null) 'kind': kind.dbValue,
          if (photoUrl != null) 'photo_url': photoUrl,
          if (clearPhoto) 'photo_url': null,
        })
        .eq('id', id)
        .select()
        .single();
    _changes.bikes();
    return BikeRecord.fromJson(Map<String, dynamic>.from(row));
  }

  /// Uploads a photo for [bike] and points the bike at it. Each upload gets a
  /// new file name so CDN/image caches never show the old photo; the previous
  /// file is removed best-effort.
  Future<BikeRecord> setPhoto(BikeRecord bike, XFile photo) async {
    final bytes = await photo.readAsBytes();
    final ext = _extension(photo);
    final path =
        '${bike.userId}/${bike.id}-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage.from(photoBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            cacheControl: '31536000',
          ),
        );
    final url = _client.storage.from(photoBucket).getPublicUrl(path);
    final updated = await update(bike.id, photoUrl: url);
    await _removeStoredPhoto(bike.photoUrl);
    return updated;
  }

  Future<BikeRecord> removePhoto(BikeRecord bike) async {
    final updated = await update(bike.id, clearPhoto: true);
    await _removeStoredPhoto(bike.photoUrl);
    return updated;
  }

  /// Deletes [bike] and its photo. Its rides stay, credited to no bike; if
  /// it was the primary bike, the oldest one left takes over.
  Future<void> delete(BikeRecord bike) async {
    await _client.from('bikes').delete().eq('id', bike.id);
    if (bike.isPrimary) {
      final next = await _client
          .from('bikes')
          .select('id')
          .eq('user_id', bike.userId)
          .order('created_at')
          .limit(1)
          .maybeSingle();
      if (next != null) {
        await _client
            .from('bikes')
            .update({'is_primary': true}).eq('id', next['id'] as String);
      }
    }
    await _removeStoredPhoto(bike.photoUrl);
    _changes.bikes();
    _changes.rides(); // their cards no longer name the bike
  }

  Future<void> _removeStoredPhoto(String? url) async {
    if (url == null) return;
    final marker = '/$photoBucket/';
    final i = url.indexOf(marker);
    if (i < 0) return;
    try {
      await _client.storage
          .from(photoBucket)
          .remove([url.substring(i + marker.length)]);
    } catch (_) {
      // An orphaned file is harmless; don't fail the edit over it.
    }
  }

  static String _extension(XFile f) {
    final name = f.name.toLowerCase();
    return name.endsWith('.png') ? 'png' : 'jpg';
  }
}
