import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/when.dart';
import 'package:suite_phone/sms/bubble.dart';
import 'package:suite_phone/sms/composer.dart';
import 'package:suite_phone/sms/conversation.dart';
import 'package:suite_phone/sms/conversation_bar.dart';
import 'package:suite_phone/sms/conversation_presence.dart';
import 'package:suite_phone/sms/message.dart';
import 'package:suite_phone/sms/message_actions.dart';
import 'package:suite_phone/sms/sms.dart';

/// The messages with one person or group.
class ConversationPage extends StatefulWidget {
  const new({
    required this.sms,
    required this.threadId,
    required this.numbers,
    this.around,
    super.key,
  });

  final Sms sms;
  final int threadId;
  final List<String> numbers;

  /// Show the messages of this time first, not the newest.
  final DateTime? around;

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  late final Conversation _conversation = Conversation(
    _sms,
    widget.threadId,
    widget.numbers,
    around: widget.around,
  );
  late final _actions = MessageActions(context, _sms, _conversation);
  late final ScrollController _scroll;
  late final StreamSubscription<void> _changes;
  final GlobalKey _center = GlobalKey();

  /// Messages newer than this grow downwards from it, so that they do not move
  /// what the user is reading. Null while everything grows from the bottom.
  late DateTime? _pivot = widget.around;
  Message? _newest;

  /// The newest message is out of sight, or came unseen.
  var _far = false;
  var _news = false;
  var _dependenciesKnown = false;

  Sms get _sms => widget.sms;

  @override
  void initState() {
    super.initState();
    _conversation.addListener(_loaded);
    _changes = _sms.android.changes.listen((_) => _conversation.reload());
    unawaited(_conversation.reload());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dependenciesKnown) return;
    _dependenciesKnown = true;
    // A search hit starts a bit above the bottom, to show what followed it.
    final below = MediaQuery.sizeOf(context).height / 4;
    _scroll = ScrollController(
      initialScrollOffset: widget.around == null ? 0 : -below,
    )..addListener(_scrolled);
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    _conversation.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _loaded() {
    final before = _newest;
    _newest = _conversation.messages.firstOrNull;
    final isNew = _newest?.id != before?.id || _newest?.date != before?.date;
    if (_scroll.hasClients && before != null && isNew) {
      if (_scroll.position.extentBefore < 48) {
        _pivot = null;
        _scroll.jumpTo(0);
      } else {
        _pivot ??= before.date;
        _news = true;
      }
    }
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (before == null) _fillHole();
      _watchDistance();
      if (_conversation.error == null) _loadOlder();
    });
  }

  /// A search hit near the first message would leave the top empty.
  void _fillHole() {
    final sliver = _center.currentContext!.findRenderObject()! as RenderSliver;
    final position = _scroll.position;
    final hole =
        position.pixels +
        position.viewportDimension -
        sliver.geometry!.scrollExtent;
    if (hole > 0 && position.pixels > position.minScrollExtent) {
      _scroll.jumpTo(
        (position.pixels - hole).clamp(position.minScrollExtent, 0),
      );
    }
  }

  void _loadOlder() {
    if (_scroll.position.extentAfter < 800) unawaited(_conversation.older());
  }

  void _scrolled() {
    _loadOlder();
    _watchDistance();
  }

  void _watchDistance() {
    final below = _scroll.position.extentBefore;
    final far = below > 400;
    final news = _news && below > 48;
    if (far == _far && news == _news) return;
    setState(() {
      _far = far;
      _news = news;
    });
  }

  void _toNewest() {
    setState(() {
      _pivot = null;
      _news = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _sent() {
    _toNewest();
    unawaited(_conversation.reload());
  }

  @override
  Widget build(BuildContext context) => ConversationPresence(
    sms: _sms,
    conversation: _conversation,
    child: Scaffold(
      appBar: ConversationBar(
        sms: _sms,
        threadId: widget.threadId,
        numbers: widget.numbers,
      ),
      body: LayoutBuilder(
        builder: (context, room) => Column(
          children: [
            Expanded(
              child: SafeArea(top: false, bottom: false, child: _content()),
            ),
            // With the keyboard open in landscape little is left for both.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: room.maxHeight),
              child: Composer(
                sms: _sms,
                threadId: widget.threadId,
                numbers: widget.numbers,
                onSent: _sent,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _content() {
    if (_conversation.messages.isNotEmpty) {
      return Stack(
        alignment: Alignment.bottomRight,
        children: [_list(), if (_far || _news) _newestButton()],
      );
    }
    if (_conversation.error case final error?) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            children: [
              EmptyState(
                icon: Icons.error_outline,
                title: 'Could not read the messages',
                message: error,
              ),
              FilledButton(
                onPressed: _conversation.reload,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    if (!_conversation.loaded) return const SizedBox.expand();
    return const Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: Icons.chat_bubble_outline,
          title: 'No messages yet',
          message: 'Write the first one below.',
        ),
      ),
    );
  }

  Widget _newestButton() => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: _news
        ? FloatingActionButton.extended(
            heroTag: null,
            tooltip: 'Newest messages',
            onPressed: _toNewest,
            icon: const Icon(Icons.arrow_downward),
            label: const Text('New message'),
          )
        : FloatingActionButton.small(
            heroTag: null,
            tooltip: 'Newest messages',
            onPressed: _toNewest,
            child: const Icon(Icons.arrow_downward),
          ),
  );

  Widget _list() {
    final messages = _conversation.messages;
    final pivot = _pivot;
    final newer = pivot == null
        ? 0
        : messages.takeWhile((message) => message.date.isAfter(pivot)).length;
    final places = {for (final (i, message) in messages.indexed) message.id: i};
    // Keeps the state of a bubble, such as its picture, when it moves.
    int? place(Key key) => places[(key as ValueKey<String>).value];
    return CustomScrollView(
      controller: _scroll,
      reverse: true,
      center: _center,
      slivers: [
        SliverList.builder(
          itemCount: newer,
          itemBuilder: (_, i) => _item(newer - 1 - i),
          findChildIndexCallback: (key) => switch (place(key)) {
            final i? when i < newer => newer - 1 - i,
            _ => null,
          },
        ),
        SliverList.builder(
          key: _center,
          itemCount: messages.length - newer,
          itemBuilder: (_, i) => _item(newer + i),
          findChildIndexCallback: (key) => switch (place(key)) {
            final i? when i >= newer => i - newer,
            _ => null,
          },
        ),
      ],
    );
  }

  Widget _item(int i) {
    final messages = _conversation.messages;
    final message = messages[i];
    final older = i + 1 < messages.length ? messages[i + 1] : null;
    final newDay = !DateUtils.isSameDay(older?.date, message.date);
    final newSender = newDay || older!.mine || older.number != message.number;
    return Column(
      key: ValueKey(message.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (newDay)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              dayName(message.date, _sms.store.now()),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        Bubble(
          message: message,
          actions: _actions,
          sender: _conversation.isGroup && !message.mine && newSender
              ? _sms.people.nameOf(message.number)
              : '',
          isHit: message.date == widget.around,
        ),
      ],
    );
  }
}
