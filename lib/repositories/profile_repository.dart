import 'package:image_picker/image_picker.dart' show XFile;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../services/data_changes.dart';
import '../services/kept_rows.dart';
import '../usernames.dart';
import 'postgrest_errors.dart';

class ProfileRepository {
  ProfileRepository({
    required SupabaseClient client,
    required DataChanges changes,
    KeptRows? kept,
  })  : _client = client,
        _changes = changes,
        _kept = kept;

  final SupabaseClient _client;
  final DataChanges _changes;
  final KeptRows? _kept;

  Future<Profile?> getById(String id) async {
    final row =
        await _client.from('profiles').select().eq('id', id).maybeSingle();
    if (row == null) return null;
    if (id == _client.auth.currentUser?.id) _kept?.write(id, 'profile', row);
    return Profile.fromJson(Map<String, dynamic>.from(row));
  }

  /// The rider's own profile as last loaded; null if none is kept.
  Future<Profile?> keptById(String id) async {
    final row = await _kept?.read(id, 'profile');
    return row is Map ? Profile.fromJson(Map<String, dynamic>.from(row)) : null;
  }

  /// Whether [username] is free for the signed-in rider: not another rider's
  /// profile and not reserved by someone else on the landing site. The
  /// database decides (`username_status()`, migration
  /// 20261027000000_reserved_usernames); a username the rider reserved
  /// themselves counts as available.
  Future<bool> _isUsernameAvailable(String username,
      {String? excludingUserId}) async {
    try {
      final status = await _client.rpc('username_status',
          params: {'p_username': username.toLowerCase()});
      return status == 'available';
    } on PostgrestException catch (e) {
      // Databases without username_status() yet: check profiles only.
      if (!e.isMissingFunction) rethrow;
    }
    final q = _client
        .from('profiles')
        .select('id')
        .eq('username', username.toLowerCase());
    final row = await q.maybeSingle();
    if (row == null) return true;
    if (excludingUserId != null && row['id'] == excludingUserId) return true;
    return false;
  }

  /// Why [username] can or can't be had by the signed-in rider ([userId]):
  /// free (or already theirs, including a name they reserved when
  /// pre-registering), another rider's, or reserved by someone else.
  Future<UsernameStatus> usernameStatus(String username,
      {String? userId}) async {
    final name = normalizeUsername(username);
    if (usernameProblem(name) != null) return UsernameStatus.invalid;
    try {
      final result =
          await _client.rpc('username_status', params: {'p_username': name});
      return UsernameStatus.parse(result);
    } on PostgrestException catch (e) {
      // Databases without username_status() yet: check profiles only.
      if (!e.isMissingFunction) rethrow;
      final free = await _isUsernameAvailable(name, excludingUserId: userId);
      return free ? UsernameStatus.available : UsernameStatus.taken;
    }
  }

  /// The username the signed-in rider reserved when they pre-registered on
  /// the landing site, while it's still theirs. Null if there's none, or it
  /// can't be found out right now.
  Future<String?> myReservedUsername() async {
    try {
      final result = await _client.rpc('my_reserved_username');
      return result is String && result.isNotEmpty ? result : null;
    } catch (_) {
      return null;
    }
  }

  /// Changes rider [id]'s username. Throws [UsernameUnavailableException]
  /// if another rider has it, or reserved it, by the time it saves.
  Future<Profile> setUsername(String id, String username) async {
    final name = normalizeUsername(username);
    try {
      return await update(id, username: name);
    } on PostgrestException catch (e) {
      if (!e.isDuplicate) rethrow;
      throw UsernameUnavailableException(
        name,
        e.hint == 'username_reserved'
            ? UsernameStatus.reserved
            : UsernameStatus.taken,
      );
    }
  }

  /// Profile photos live in the bike photos bucket, in the rider's own
  /// folder (which only they can write to).
  static const _photoBucket = 'bike-photos';

  /// Uploads [photo] as [profile]'s picture and points the profile at it.
  /// Each upload gets a new name so caches never show the old one; the
  /// previous file is removed best-effort.
  Future<Profile> setAvatar(Profile profile, XFile photo) async {
    final bytes = await photo.readAsBytes();
    final png = photo.name.toLowerCase().endsWith('.png');
    final path = '${profile.id}/avatar-'
        '${DateTime.now().millisecondsSinceEpoch}.${png ? 'png' : 'jpg'}';
    await _client.storage.from(_photoBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: png ? 'image/png' : 'image/jpeg',
            cacheControl: '31536000',
          ),
        );
    final url = _client.storage.from(_photoBucket).getPublicUrl(path);
    final updated = await update(profile.id, avatarUrl: url);
    await _removeStoredAvatar(profile.avatarUrl);
    _changes.rides(); // ride cards show the new picture
    return updated;
  }

  /// Goes back to initials.
  Future<Profile> removeAvatar(Profile profile) async {
    final updated = await update(profile.id, clearAvatar: true);
    await _removeStoredAvatar(profile.avatarUrl);
    _changes.rides();
    return updated;
  }

  Future<void> _removeStoredAvatar(String? url) async {
    if (url == null) return;
    const marker = '/$_photoBucket/';
    final i = url.indexOf(marker);
    if (i < 0) return;
    try {
      await _client.storage
          .from(_photoBucket)
          .remove([url.substring(i + marker.length)]);
    } catch (_) {
      // An orphaned file is harmless; don't fail the change over it.
    }
  }

  Future<Profile> update(
    String id, {
    String? username,
    String? displayName,
    String? city,
    String? country,
    String? bio,
    String? avatarUrl,
    bool clearAvatar = false,
    bool? onboardingCompleted,
  }) async {
    final payload = <String, dynamic>{};
    if (country != null) payload['country'] = country.toUpperCase();
    if (username != null) payload['username'] = username.toLowerCase();
    if (displayName != null) payload['display_name'] = displayName;
    if (city != null) payload['city'] = city;
    if (bio != null) payload['bio'] = bio;
    if (avatarUrl != null) payload['avatar_url'] = avatarUrl;
    if (clearAvatar) payload['avatar_url'] = null;
    if (onboardingCompleted != null) {
      payload['onboarding_completed'] = onboardingCompleted;
    }

    final row = await _client
        .from('profiles')
        .update(payload)
        .eq('id', id)
        .select()
        .single();
    return Profile.fromJson(Map<String, dynamic>.from(row));
  }

  Future<({int followers, int following})> followCounts(String id) async {
    final results = await Future.wait([
      _client.from('follows').count(CountOption.exact).eq('following_id', id),
      _client.from('follows').count(CountOption.exact).eq('follower_id', id),
    ]);
    return (followers: results[0], following: results[1]);
  }

  /// Riders whose username matches [query] (all riders when empty),
  /// newest first, excluding [excludeId].
  Future<List<Profile>> search(String query,
      {String? excludeId, int limit = 30}) async {
    var q = _client.from('profiles').select().eq('onboarding_completed', true);
    // "@dhruv" finds dhruv too.
    final term = query.trim().replaceAll(RegExp(r'[%,()*@]'), '');
    if (term.isNotEmpty) {
      // Riders are known by their usernames only.
      q = q.ilike('username', '%$term%');
    }
    if (excludeId != null) q = q.neq('id', excludeId);
    final rows =
        await q.order('created_at', ascending: false).limit(limit) as List;
    return rows
        .map((e) => Profile.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Ids of the riders [userId] follows.
  Future<Set<String>> followingIds(String userId) async {
    final rows = await _client
        .from('follows')
        .select('following_id')
        .eq('follower_id', userId) as List;
    return rows.map((r) => r['following_id'] as String).toSet();
  }

  Future<void> follow(String followerId, String followingId) async {
    await _client.from('follows').upsert(
      {'follower_id': followerId, 'following_id': followingId},
      onConflict: 'follower_id,following_id',
      ignoreDuplicates: true,
    );
    _changes.follows();
  }

  Future<void> unfollow(String followerId, String followingId) async {
    await _client
        .from('follows')
        .delete()
        .eq('follower_id', followerId)
        .eq('following_id', followingId);
    _changes.follows();
  }
}
