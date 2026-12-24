import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/services.dart';
import 'package:suite_phone/calls/dialer.dart';
import 'package:suite_phone/calls/key_pad.dart';
import 'package:suite_phone/calls/t9.dart';
import 'package:suite_phone/contacts/avatar.dart';
import 'package:suite_phone/contacts/contact.dart';

class DialPadPage extends StatefulWidget {
  const new({required this.services, this.number = '', super.key});

  final Services services;

  /// Filled in by a `tel:` link; nothing is called until the user says so.
  final String number;

  @override
  State<DialPadPage> createState() => _DialPadPageState();
}

class _DialPadPageState extends State<DialPadPage> {
  late final _number = TextEditingController(text: widget.number);

  @override
  void initState() {
    super.initState();
    _number.selection = TextSelection.collapsed(offset: _number.text.length);
    _number.addListener(() => setState(() {}));
    unawaited(widget.services.directory.reload());
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  /// Replaces the selection, or inserts at the cursor.
  void _type(String text) {
    final value = _number.value;
    final selection = value.selection;
    _number.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, text),
      selection: TextSelection.collapsed(offset: selection.start + text.length),
    );
  }

  void _erase() {
    final value = _number.value;
    var selection = value.selection;
    if (selection.isCollapsed) {
      if (selection.start == 0) return;
      selection = TextSelection(
        baseOffset: selection.start - 1,
        extentOffset: selection.start,
      );
    }
    _number.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, ''),
      selection: TextSelection.collapsed(offset: selection.start),
    );
  }

  Future<void> _call(String number) async {
    final placed = await dial(context, widget.services.android, number);
    if (placed && mounted) _number.clear();
  }

  List<(ContactSummary, String)> _suggestions() {
    final typed = _number.text;
    return [
      for (final contact in widget.services.directory.contacts)
        if (contact.numbers.isNotEmpty &&
            t9Matches(contact.name, contact.numbers, typed))
          (
            contact,
            contact.numbers.firstWhere(
              (n) => t9Matches('', [n], typed),
              orElse: () => contact.numbers.first,
            ),
          ),
    ].take(20).toList();
  }

  Widget _matches() => ListenableBuilder(
    listenable: widget.services.directory,
    builder: (context, _) {
      final matches = _suggestions();
      return ListView.builder(
        itemCount: matches.length,
        itemBuilder: (context, i) {
          final (contact, number) = matches[i];
          return ListTile(
            leading: Avatar(
              android: widget.services.android,
              name: contact.name,
              photoUri: contact.photoUri,
            ),
            title: Text(contact.name),
            subtitle: Text(number),
            onTap: () => _call(number),
          );
        },
      );
    },
  );

  Widget _pad() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: TextField(
          controller: _number,
          keyboardType: TextInputType.none,
          autofocus: true,
          showCursor: true,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9+*#,; ()-]')),
          ],
          // one-look: the number is what the dialler shows, not a form field
          decoration: const InputDecoration(
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            hintText: 'Number',
          ),
          onSubmitted: _call,
        ),
      ),
      Flexible(
        child: KeyPad(
          onKey: _type,
          onLongOne: () => dialVoicemail(context, widget.services.android),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            const SizedBox(width: 48),
            IconButton.filled(
              tooltip: 'Call',
              style: AppButton.filled(AppButtonTone.success)
                  .merge(AppButton.big),
              onPressed: () => _call(_number.text),
              icon: const Icon(Icons.call),
            ),
            IconButton(
              // No tooltip: its long press would win over erasing everything.
              icon: const Icon(Icons.backspace, semanticLabel: 'Erase'),
              onPressed: _erase,
              onLongPress: _number.clear,
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    return Scaffold(
      appBar: wide ? null : AppBar(title: const Text('Dial')),
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: BackButton(),
                        ),
                        Expanded(child: _matches()),
                      ],
                    ),
                  ),
                  Expanded(child: _pad()),
                ],
              )
            : Column(
                children: [
                  Expanded(child: _matches()),
                  Flexible(flex: 3, child: _pad()),
                ],
              ),
      ),
    );
  }
}
