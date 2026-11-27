import 'package:supabase_flutter/supabase_flutter.dart';

/// What a PostgREST error means for the app. Its code is Postgres's
/// SQLSTATE ("23505"), or PostgREST's own ("PGRST202").
extension PostgrestErrors on PostgrestException {
  /// The row is already there (a unique key).
  bool get isDuplicate => code == '23505';

  /// It points at a row that isn't there any more (a foreign key).
  bool get isMissingReference => code == '23503';

  /// The database function isn't on the server yet (a migration not
  /// applied).
  bool get isMissingFunction => code == 'PGRST202' || code == '42883';

  /// A column isn't on the server yet (a migration not applied).
  bool get isMissingColumn => code == '42703';

  /// Worth trying again later: the database was unreachable, busy or shut
  /// down for a moment. Anything else is a refusal that will repeat.
  bool get isTransient {
    final c = code ?? '';
    return c.isEmpty ||
        c.startsWith('08') || // connection
        c.startsWith('40') || // transaction rolled back (deadlock)
        c.startsWith('53') || // out of resources
        c.startsWith('57'); // shut down, cancelled
  }
}
