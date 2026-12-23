import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/text/parts.dart';

/// Says that a message is an MMS or how many SMS it takes, once that matters.
class MessageCost extends StatelessWidget {
  const new({required this.text, required this.isMms, super.key});

  final String text;
  final bool isMms;

  @override
  Widget build(BuildContext context) {
    if (isMms) return const Text('MMS');
    final (:parts, :left, unicode: _) = countParts(text);
    if (parts == 1 && left > 20) return const SizedBox.shrink();
    final messages = parts == 1 ? 'message' : 'messages';
    return Text(
      '$left / $parts',
      semanticsLabel: '$left characters left, $parts $messages',
    );
  }
}
