import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/core.dart';
import '../repositories/feedback_repository.dart';
import '../theme.dart';

/// The popup for sending the team an idea, a bug or anything else. Says
/// thanks once it's saved.
Future<void> showFeedbackDialog(BuildContext context) async {
  final sent = await showDialog<bool>(
    context: context,
    builder: (_) => const _FeedbackDialog(),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Thanks! Your feedback reached the team.')));
  }
}

/// "Suggest feedback", the width of Profile, under the rider's name where
/// it's easy to find.
class FeedbackButton extends StatelessWidget {
  const FeedbackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.accent,
      // The tint alone sets it apart: no outline on top of it.
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        customBorder:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onTap: () => showFeedbackDialog(context),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded,
                  size: 22, color: AppColors.primary),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Suggest feedback',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.foreground)),
                    SizedBox(height: 2),
                    Text('Ideas, bugs, anything. Straight to the team.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13, color: AppColors.mutedForeground)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.mutedForeground),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedbackDialog extends ConsumerStatefulWidget {
  const _FeedbackDialog();

  @override
  ConsumerState<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends ConsumerState<_FeedbackDialog> {
  final _text = TextEditingController();
  FeedbackKind _kind = FeedbackKind.idea;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(feedbackRepositoryProvider).send(_kind, _text.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e is TooMuchFeedback
            ? 'That\'s a lot of feedback for one day. Try again tomorrow.'
            : 'Couldn\'t send it. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _text.text.trim().isNotEmpty && !_sending;
    return Dialog(
      backgroundColor: AppColors.card,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: AppColors.accent),
                  child: const Icon(Icons.lightbulb_outline_rounded,
                      color: AppColors.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                    child: Text('Suggest feedback',
                        style: displayStyle(size: 20))),
                IconButton(
                  onPressed:
                      _sending ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'Close',
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'An idea, a bug, anything. It goes straight to the team.',
              style: TextStyle(fontSize: 14, color: AppColors.mutedForeground),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final k in FeedbackKind.values)
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _kind == k,
                    onSelected:
                        _sending ? null : (_) => setState(() => _kind = k),
                    showCheckmark: false,
                    selectedColor: AppColors.accent,
                    backgroundColor: AppColors.secondary,
                    side: BorderSide(
                        color: _kind == k
                            ? AppColors.primary.withValues(alpha: 0.5)
                            : Colors.transparent),
                    labelStyle: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _kind == k
                            ? AppColors.accentForeground
                            : AppColors.mutedForeground),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              enabled: !_sending,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              maxLength: FeedbackRepository.maxLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: switch (_kind) {
                  FeedbackKind.idea => 'What would make Throttle better?',
                  FeedbackKind.bug => 'What went wrong, and where?',
                  FeedbackKind.other => 'Tell us anything',
                },
                filled: true,
                fillColor: AppColors.secondary,
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!,
                  style: const TextStyle(fontSize: 13, color: Colors.red)),
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: ready ? _send : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _sending
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Send feedback',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
