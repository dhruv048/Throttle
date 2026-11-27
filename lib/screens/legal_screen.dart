import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// A legal page (the privacy policy or the terms), as the app keeps it.
class LegalDoc {
  const LegalDoc(
      {required this.title, required this.updated, required this.blocks});

  final String title;

  /// "Last updated 19 November 2026".
  final String updated;
  final List<LegalBlock> blocks;
}

enum LegalBlockKind { heading, paragraph, bullet }

/// A heading, paragraph or bullet point. Its text may have **bold** parts
/// and [links](url).
class LegalBlock {
  const LegalBlock.heading(this.text) : kind = LegalBlockKind.heading;
  const LegalBlock.paragraph(this.text) : kind = LegalBlockKind.paragraph;
  const LegalBlock.bullet(this.text) : kind = LegalBlockKind.bullet;

  final LegalBlockKind kind;
  final String text;
}

/// Shows a [LegalDoc] on a page of its own.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});

  final LegalDoc doc;

  static Future<void> open(BuildContext context, LegalDoc doc) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => LegalScreen(doc: doc)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Text(doc.title,
                    style: displayStyle(size: 32).copyWith(height: 1.1)),
                const SizedBox(height: 6),
                Text(doc.updated, style: monoStyle(size: 11, tracking: 0)),
                for (final block in doc.blocks) _block(block),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _block(LegalBlock block) {
    const body =
        TextStyle(fontSize: 15, height: 1.5, color: AppColors.foreground);
    switch (block.kind) {
      case LegalBlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 4),
          child: Text(block.text,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.foreground)),
        );
      case LegalBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _RichText(block.text, style: body),
        );
      case LegalBlockKind.bullet:
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 10, 0),
                child: Text('•', style: body),
              ),
              Expanded(child: _RichText(block.text, style: body)),
            ],
          ),
        );
    }
  }
}

/// [text] with its **bold** parts bold and its [links](url) tappable.
class _RichText extends StatefulWidget {
  const _RichText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  State<_RichText> createState() => _RichTextState();
}

class _RichTextState extends State<_RichText> {
  static final _markup = RegExp(r'\*\*(.+?)\*\*|\[(.+?)\]\((.+?)\)');

  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final tap in _taps) {
      tap.dispose();
    }
    super.dispose();
  }

  List<InlineSpan> _spans() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in _markup.allMatches(widget.text)) {
      if (m.start > at) {
        spans.add(TextSpan(text: widget.text.substring(at, m.start)));
      }
      if (m.group(1) != null) {
        spans.add(TextSpan(
            text: m.group(1),
            style: const TextStyle(fontWeight: FontWeight.w700)));
      } else {
        final url = Uri.parse(m.group(3)!);
        final tap = TapGestureRecognizer()
          ..onTap = () => launchUrl(url, mode: LaunchMode.externalApplication);
        _taps.add(tap);
        spans.add(TextSpan(
          text: m.group(2),
          recognizer: tap,
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.primary,
          ),
        ));
      }
      at = m.end;
    }
    if (at < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(at)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) =>
      Text.rich(TextSpan(children: _spans()), style: widget.style);
}
