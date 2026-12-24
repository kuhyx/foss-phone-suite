import 'package:flutter/widgets.dart';
import 'package:kuhy_clock/main.dart' as app;
import 'package:kuhy_clock/src/clock_channel.dart';
import 'package:kuhy_clock/src/site/site_clock.dart';
import 'package:kuhy_clock/src/site/sound_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_site/suite_site.dart';

import 'browser_noise.dart';

/// The clock for https://kuhy.duckdns.org/apps: the page itself keeps the alarms and rings them.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final noise = BrowserNoise();
  late final SiteClock clock;
  final send = sendEvents(ClockChannel.events, () => clock.state);
  clock = SiteClock(await SharedPreferences.getInstance(), noise: noise, changed: send)..open();
  answerSystemCalls();
  answerCalls(ClockChannel.methods, (method, arguments) async {
    if (method == 'pickSound') {
      final picked = await chooseSound(_navigator()!.context, arguments['sound'] as String?, noise.sample);
      noise.stop();
      return picked == null ? null : {'sound': picked.sound, 'name': picked.name};
    }
    if (method == 'saveAlarm' || method == 'startTimer') noise.askToNotify();
    return clock.answer(method, arguments);
  });
  everyHalfSecond(clock.tick);
  await app.main(const []);
}

/// The app's navigator: the sound picker belongs to the app, but nothing here has built it.
NavigatorState? _navigator() {
  NavigatorState? found;
  void visit(Element element) {
    if (element case StatefulElement(state: final NavigatorState navigator)) {
      found = navigator;
    } else if (found == null) {
      element.visitChildren(visit);
    }
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}
