import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What a rider's feedback is about.
enum FeedbackKind {
  idea('Idea'),
  bug('Bug'),
  other('Other');

  const FeedbackKind(this.label);
  final String label;
}

/// Feedback riders send from Profile, into `feedback` (see the feedback
/// migration). Riders can add theirs; only admins read them.
class FeedbackRepository {
  FeedbackRepository({required SupabaseClient client}) : _client = client;

  final SupabaseClient _client;

  static const maxLength = 2000;

  /// Throws [TooMuchFeedback] once the rider has sent the day's share (the
  /// database refuses more).
  Future<void> send(FeedbackKind kind, String message) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('Not signed in');
    try {
      await _client.from('feedback').insert({
        'user_id': uid,
        'kind': kind.name,
        'message': message.trim(),
        'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      });
    } on PostgrestException catch (e) {
      if (!e.message.contains('too_much_feedback')) rethrow;
      throw const TooMuchFeedback();
    }
  }
}

class TooMuchFeedback implements Exception {
  const TooMuchFeedback();
}
