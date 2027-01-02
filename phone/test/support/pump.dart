import 'package:clear_focus/clear_focus.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suite_phone/app/features.dart';
import 'package:suite_phone/app/services.dart';

import 'fake_android.dart';

/// Ways the user may hold or set up the phone. Every page has to fit all.
enum Look {
  portrait(Size(411, 914)),
  landscape(Size(914, 411)),
  largeText(Size(411, 914), scale: 2),
  largeLandscape(Size(914, 411), scale: 1.6),
  dark(Size(411, 914), brightness: Brightness.dark);

  new(this.size, {this.scale = 1, this.brightness = Brightness.light});

  final Size size;
  final double scale;
  final Brightness brightness;
}

Future<void> pushPage(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

extension Pump on WidgetTester {
  /// A Pixel 6a sized screen with the system bars drawn over the app.
  void look(Look look) {
    final wide = look.size.width > look.size.height;
    view
      ..devicePixelRatio = 1
      ..physicalSize = look.size
      ..padding = FakeViewPadding(top: 32, bottom: 24, left: wide ? 48 : 0);
    platformDispatcher
      ..textScaleFactorTestValue = look.scale
      ..platformBrightnessTestValue = look.brightness;
    addTearDown(() {
      view.reset();
      platformDispatcher.clearAllTestValues();
    });
  }

  /// Shows [page] the way the app does and waits until it is still.
  Future<Services> open(
    FakeAndroid android,
    Widget Function(Services services) page, {
    Look look = Look.portrait,
    Messaging messaging = messaging,
    bool settle = true,
  }) async {
    this.look(look);
    final services = Services(android, messaging: messaging);
    await pumpWidget(
      MaterialApp(
        builder: ClearFocus.builder,
        theme: buildLightTheme(),
        darkTheme: buildDarkTheme(),
        home: page(services),
      ),
    );
    settle ? await pumpAndSettle() : await pump();
    return services;
  }

  /// Shows a button labelled "go" that runs [action].
  Future<void> openAction(
    FakeAndroid android,
    Future<void> Function(BuildContext context, Services services) action, {
    Look look = Look.portrait,
  }) => open(
    android,
    (services) => Scaffold(
      body: Center(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => action(context, services),
            child: const Text('go'),
          ),
        ),
      ),
    ),
    look: look,
  );

  Future<void> tapOn(Finder finder) async {
    await ensureVisible(finder);
    await pumpAndSettle();
    await tap(finder);
    await pumpAndSettle();
  }

  /// Android's own way back: a page draws no button for it.
  Future<void> systemBack() async {
    await binding.handlePopRoute();
    await pumpAndSettle();
  }

  Future<void> tapText(String text) => tapOn(find.text(text));

  Future<void> tapTip(String tooltip) => tapOn(find.byTooltip(tooltip));

  /// Closes a sheet or a dialog by tapping next to it.
  Future<void> tapOutside() async {
    await tapAt(const Offset(60, 60));
    await pumpAndSettle();
  }

  /// The user switches to another app and comes back.
  Future<void> leaveAndReturn() async {
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);
    await pumpAndSettle();
  }
}
