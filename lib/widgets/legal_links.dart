import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../legal/legal_docs.dart';
import '../screens/legal_screen.dart';
import '../theme.dart';

/// "By continuing, you agree to our Terms of Use and Privacy Policy.",
/// each opening that page in the app.
class AgreeToTerms extends StatefulWidget {
  const AgreeToTerms(
      {super.key,
      this.color,
      this.linkColor,
      this.textAlign = TextAlign.center});

  final Color? color;

  /// The links' colour; the text's without one.
  final Color? linkColor;
  final TextAlign textAlign;

  @override
  State<AgreeToTerms> createState() => _AgreeToTermsState();
}

class _AgreeToTermsState extends State<AgreeToTerms> {
  late final _terms = _tap(termsOfUse);
  late final _privacy = _tap(privacyPolicy);

  TapGestureRecognizer _tap(LegalDoc doc) =>
      TapGestureRecognizer()..onTap = () => LegalScreen.open(context, doc);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? AppColors.mutedForeground;
    final linkColor = widget.linkColor ?? color;
    final link = TextStyle(
      fontWeight: widget.linkColor == null ? FontWeight.w700 : FontWeight.w500,
      color: linkColor,
      decoration: TextDecoration.underline,
      decorationColor: linkColor,
    );
    return Semantics(
      container: true,
      child: Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'By continuing, you agree to our '),
          TextSpan(text: 'Terms of Use', style: link, recognizer: _terms),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
          const TextSpan(text: '.'),
        ]),
        textAlign: widget.textAlign,
        style: TextStyle(fontSize: 12, height: 1.45, color: color),
      ),
    );
  }
}
