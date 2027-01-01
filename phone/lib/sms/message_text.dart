import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/text/spans.dart';

/// The text of a message, in which links and phone numbers can be tapped.
class MessageText extends StatelessWidget {
  const new(
    this.text, {
    required this.onLink,
    required this.onPhone,
    this.style,
    super.key,
  });

  final String text;
  final void Function(String uri) onLink;
  final void Function(String number) onPhone;
  final TextStyle? style;

  /// A widget of its own, which the keyboard can reach: a recognizer on a
  /// span takes a finger only.
  InlineSpan _tappable(String text, VoidCallback onTap) => WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: MergeSemantics(
      child: Semantics(
        link: true,
        child: AppTap(
          onTap: onTap,
          child: Text(
            text,
            // wcag-ok: the WidgetSpan scales it with the text around it
            textScaler: TextScaler.noScaling,
            style: (style ?? const TextStyle()).copyWith(
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        for (final (text: piece, :kind, :target) in spansOf(text))
          switch (kind) {
            SpanKind.text => TextSpan(text: piece),
            SpanKind.link => _tappable(piece, () => onLink(target)),
            SpanKind.phone => _tappable(piece, () => onPhone(target)),
          },
      ],
    ),
    style: style,
  );
}
