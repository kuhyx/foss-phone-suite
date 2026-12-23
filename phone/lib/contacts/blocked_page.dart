import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/attempt.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/contacts/empty.dart';

class BlockedPage extends StatefulWidget {
  const new({required this.services, super.key});

  final Services services;

  @override
  State<BlockedPage> createState() => _BlockedPageState();
}

class _BlockedPageState extends State<BlockedPage> {
  bool? _allowed;
  Map<int, String> _numbers = const {};
  String? _error;

  Services get _services => widget.services;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final allowed = await _services.android.isDefaultDialer();
    var numbers = <int, String>{};
    String? error;
    if (allowed) {
      try {
        numbers = await _services.blocked.all();
      } on PlatformException catch (e) {
        error = e.message ?? e.code;
      }
    }
    if (mounted) {
      setState(() {
        _allowed = allowed;
        _numbers = numbers;
        _error = error;
      });
    }
  }

  Future<void> _change(String what, Future<void> Function() action) async {
    await attempt(context, what, action);
    await _load();
  }

  Future<void> _add() async {
    var typed = '';
    final number = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        // Else the keyboard of a phone held sideways hides what is typed.
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.sm,
        ),
        title: const Text('Block a number'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Number'),
          onChanged: (text) => typed = text,
          onSubmitted: (text) => Navigator.pop(context, text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, typed),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (number == null || number.trim().isEmpty || !mounted) return;
    await _change('block the number', () => _services.blocked.block(number));
  }

  Widget _body() {
    if (_allowed == null) return const SizedBox.shrink();
    if (!_allowed!) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            children: [
              const EmptyState(
                icon: Icons.block,
                title: 'Not the default phone app',
                message: 'Android lets only that app block numbers.',
              ),
              FilledButton(
                onPressed: () async {
                  await _services.android.requestDefaultDialer();
                  await _load();
                },
                child: const Text('Set as default'),
              ),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      return Empty(
        icon: Icons.error_outline,
        title: 'The list could not be read',
        message: '$_error Go back and try again.',
      );
    }
    if (_numbers.isEmpty) {
      return const Empty(
        icon: Icons.block,
        title: 'Nothing blocked',
        message: 'Add a number with +.',
      );
    }
    return ListView(
      // Room for the last row above the + button.
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + 88,
      ),
      children: [
        for (final MapEntry(:key, :value) in _numbers.entries)
          ListTile(
            title: Text(value),
            trailing: IconButton(
              tooltip: 'Unblock $value',
              icon: const Icon(Icons.delete),
              onPressed: () => _change(
                'unblock the number',
                () => _services.blocked.unblock(key),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Blocked numbers')),
    floatingActionButton: _allowed != true
        ? null
        : FloatingActionButton(
            tooltip: 'Block a number',
            onPressed: _add,
            child: const Icon(Icons.add),
          ),
    body: _body(),
  );
}
