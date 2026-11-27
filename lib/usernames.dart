// Usernames: 3–24 lowercase letters, numbers or underscores, unique across
// riders. The database enforces both (profiles.username is unique, and a
// name reserved on the landing site is kept for whoever reserved it: see
// supabase/migrations/20261027000000_reserved_usernames.sql).

const usernameMinLength = 3;
const usernameMaxLength = 24;
final _usernamePattern = RegExp(r'^[a-z0-9_]+$');

/// [raw] as it's stored: trimmed, lowercase, without a leading @.
String normalizeUsername(String raw) {
  final name = raw.trim().toLowerCase();
  return name.startsWith('@') ? name.substring(1) : name;
}

/// What's wrong with [name] as a username, or null if it's worth looking
/// up.
String? usernameProblem(String name) {
  if (name.isEmpty) {
    return 'Choose something fancy (or dull)';
  }
  if (!_usernamePattern.hasMatch(name)) {
    return 'Only letters, numbers and underscores';
  }
  if (name.length < usernameMinLength) {
    return 'At least $usernameMinLength characters';
  }
  if (name.length > usernameMaxLength) {
    return 'At most $usernameMaxLength characters';
  }
  return null;
}

/// Whether a username can be had, as the server sees it.
enum UsernameStatus {
  /// Free, or already the signed-in rider's (their current username, or the
  /// one they reserved).
  available,

  /// Another rider's username.
  taken,

  /// Someone else reserved it when they pre-registered.
  reserved,

  /// Not 3–24 lowercase letters, numbers or underscores.
  invalid;

  static UsernameStatus parse(Object? value) => values.firstWhere(
        (s) => s.name == value,
        orElse: () => throw FormatException('Unknown username status: $value'),
      );
}

/// Saving a username another rider has, or has reserved.
class UsernameUnavailableException implements Exception {
  const UsernameUnavailableException(this.username, this.status);

  final String username;

  /// [UsernameStatus.taken] or [UsernameStatus.reserved].
  final UsernameStatus status;

  String get message => status == UsernameStatus.reserved
      ? '@$username is reserved by a founding rider. Try another.'
      : '@$username was just taken. Try another.';

  @override
  String toString() => message;
}
