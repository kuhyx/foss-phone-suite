import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/sms/conversation.dart';
import 'package:suite_phone/sms/sms.dart';

/// While [child] is on the screen, its messages are read and not announced.
class ConversationPresence extends StatefulWidget {
  const new({
    required this.sms,
    required this.conversation,
    required this.child,
    super.key,
  });

  final Sms sms;
  final Conversation conversation;
  final Widget child;

  @override
  State<ConversationPresence> createState() => _ConversationPresenceState();
}

class _ConversationPresenceState extends State<ConversationPresence> {
  late final AppLifecycleListener _lifecycle;

  /// The page the user is looking at. A page being closed hears of it only
  /// after the one below is back, which may show the same conversation.
  static _ConversationPresenceState? _shown;

  /// No other page covers this one. A menu or question over it does not count:
  /// the messages are still seen behind it.
  var _current = false;

  Sms get _sms => widget.sms;
  Conversation get _conversation => widget.conversation;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: () => _markRead(always: true));
    _conversation.addListener(_markRead);
    _sms.access.addListener(_markRead);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The navigator stops the animations of a page that is fully covered.
    final current = TickerMode.valuesOf(context).enabled;
    if (current == _current) return;
    _current = current;
    if (!current) return _leave();
    _shown = this;
    _sms.enter(_conversation.threadId);
    _markRead(always: true);
  }

  void _leave() {
    if (_shown != this) return;
    _shown = null;
    _sms.leave(_conversation.threadId);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _conversation.removeListener(_markRead);
    _sms.access.removeListener(_markRead);
    _leave();
    super.dispose();
  }

  void _markRead({bool always = false}) {
    final visible = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
      _ => false,
    };
    if (!_current || !visible || !_sms.access.isDefault) return;
    unawaited(_conversation.markRead(always: always));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
