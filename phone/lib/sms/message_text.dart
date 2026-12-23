import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/text/spans.dart';

/// The text of a message, in which links and phone numbers can be tapped.
class MessageText extends StatefulWidget {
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

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  final _taps = <TapGestureRecognizer>[];
  late List<TextSpan> _spans = _build();

  @override
  void didUpdateWidget(MessageText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _forget();
    _spans = _build();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  void _forget() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  List<TextSpan> _build() => [
    for (final (:text, :kind, :target) in spansOf(widget.text))
      switch (kind) {
        SpanKind.text => TextSpan(text: text),
        SpanKind.link => _tappable(text, () => widget.onLink(target)),
        SpanKind.phone => _tappable(text, () => widget.onPhone(target)),
      },
  ];

  TextSpan _tappable(String text, VoidCallback onTap) {
    final tap = TapGestureRecognizer()..onTap = onTap;
    _taps.add(tap);
    return TextSpan(
      text: text,
      recognizer: tap,
      style: const TextStyle(decoration: TextDecoration.underline),
    );
  }

  @override
  Widget build(BuildContext context) =>
      Text.rich(TextSpan(children: _spans), style: widget.style);
}
