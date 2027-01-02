import 'dart:async';
import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:design_system/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuhy_files/main.dart' as app;
import 'package:kuhy_files/src/entry.dart';
import 'package:kuhy_files/src/entry_tile.dart';
import 'package:kuhy_files/src/file_jobs.dart';
import 'package:kuhy_files/src/home_page.dart';
import 'package:kuhy_files/src/job_bar.dart';
import 'package:kuhy_files/src/storage.dart';
import 'package:kuhy_files/src/view_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suite_kit/suite_kit.dart';

/// Real isolates never finish under a widget test's fake clock.
Future<R> runInline<R>(R Function() work) async => work();

/// WCAG 2.4.12: nothing of a row that a keyboard is on lies under a button
/// that floats over the page.
Future<void> expectFocusClearOfButton(WidgetTester tester) async {
  expect(find.byType(FloatingActionButton), findsOneWidget);
  final under = <String>{};
  for (var i = 0; i < 100; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final focus = primaryFocus!;
    // Only rows of a list: the corner's own buttons are on top.
    if (Scrollable.maybeOf(focus.context!) == null) {
      continue;
    }
    final corner = tester
        .widgetList<Scaffold>(find.byType(Scaffold))
        .map((page) => page.floatingActionButton);
    final floating = find.byWidgetPredicate(
      (widget) => widget is FloatingActionButton || corner.contains(widget),
    );
    for (var j = 0; j < floating.evaluate().length; j++) {
      if (focus.rect.overlaps(tester.getRect(floating.at(j)))) {
        under.add('${focus.rect}');
      }
    }
  }
  expect(under, isEmpty);
}

void main() {
  late Directory root;
  late FileJobs jobs;
  late List<MethodCall> system;
  PlatformException? failure;
  String at(String path) => '${root.path}/$path';
  File write(String path, [String text = 'x']) => File(at(path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('files_app_test');
    jobs = FileJobs(run: runInline);
    system = [];
    failure = null;
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
      ..setMockMethodCallHandler(SuiteSystem.channel, (call) async {
        system.add(call);
        if (failure case final failure?) throw failure;
        return call.method == 'has' ? true : null;
      })
      ..setMockMethodCallHandler(
        Storage.channel,
        (call) async => [
          {'path': root.path, 'label': 'Phone', 'total': 2048, 'free': 1024},
        ],
      );
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = ViewSettings(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      SuiteApp(
        title: 'Files',
        home: HomePage(jobs: jobs, settings: settings),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester, String name) async {
    await tester.longPress(find.text(name));
    await tester.pumpAndSettle();
  }

  Future<void> more(WidgetTester tester, String action) async {
    await tap(tester, find.byTooltip('Show menu'));
    await tap(tester, find.text(action));
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('the app opens on the storage page', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    expect(find.text('1.0 KB / 2.0 KB'), findsOneWidget);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Phone'), findsOneWidget);
  });

  testWidgets('walks folders by tap, breadcrumb and back', (tester) async {
    write('a/b/c.txt');
    await open(tester);
    await tap(tester, find.text('Phone'));
    await tap(tester, find.text('a'));
    await tap(tester, find.text('b'));
    expect(find.text('c.txt'), findsOneWidget);
    await tap(tester, find.widgetWithText(TextButton, 'a'));
    expect(find.byWidgetPredicate((w) => w is AppPage && w.name == 'a'), findsOneWidget);
    await back(tester);
    expect(find.byWidgetPredicate((w) => w is AppPage && w.name == 'Phone'), findsOneWidget);
    await tap(tester, find.text('a'));
    await tap(tester, find.widgetWithText(TextButton, 'Phone'));
    await back(tester);
    expect(find.text('Largest'), findsOneWidget);
    await tap(tester, find.text('Downloads'));
    expect(find.text('Unreadable'), findsOneWidget);
  });

  testWidgets('creates, renames, zips and deletes', (tester) async {
    write('old.txt');
    await open(tester);
    await tap(tester, find.text('Phone'));
    await tap(tester, find.byTooltip('Folder'));
    await tester.enterText(find.byType(TextField), 'made');
    await tap(tester, find.text('Create'));
    expect(Directory(at('made')).existsSync(), isTrue);

    await select(tester, 'old.txt');
    await more(tester, 'Rename');
    await tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    await more(tester, 'Rename');
    await tester.enterText(find.byType(TextField), 'made');
    await tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    expect(find.text('This name is taken'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'new.txt');
    await tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    expect(File(at('new.txt')).existsSync(), isTrue);

    await select(tester, 'new.txt');
    await more(tester, 'Rename');
    File(at('new.txt')).deleteSync();
    await tester.enterText(find.byType(TextField), 'late.txt');
    await tap(tester, find.widgetWithText(FilledButton, 'Rename'));
    expect(find.text('No such file or directory'), findsOneWidget);
    write('new.txt');
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    await select(tester, 'new.txt');
    await more(tester, 'Zip');
    await tap(tester, find.text('new.zip'));
    await tap(tester, find.text('Extract'));
    expect(File(at('new/new.txt')).existsSync(), isTrue);

    await select(tester, 'new.txt');
    await more(tester, 'All');
    expect(find.text('4'), findsOneWidget);
    await tap(tester, find.byTooltip('Delete'));
    expect(find.text('Delete?'), findsOneWidget);
    expect(find.text('4 items'), findsOneWidget);
    await tap(tester, find.text('Delete'));
    expect(root.listSync(), isEmpty);
    expect(find.text('Empty'), findsOneWidget);
  });

  testWidgets('copies and moves through the clipboard', (tester) async {
    write('one.txt', 'one');
    Directory(at('dst')).createSync();
    await open(tester);
    await tap(tester, find.text('Phone'));
    await select(tester, 'one.txt');
    await tap(tester, find.byTooltip('Copy'));
    expect(find.text('1 to copy'), findsOneWidget);
    await tap(tester, find.text('dst'));
    await tap(tester, find.text('Paste'));
    expect(File(at('dst/one.txt')).readAsStringSync(), 'one');
    await select(tester, 'one.txt');
    await tap(tester, find.byTooltip('Move'));
    await tap(tester, find.text('Cancel'));
    expect(jobs.clip, isNull);
    await back(tester);
    await select(tester, 'dst');
    await tap(tester, find.byTooltip('Move'));
    await tap(tester, find.text('dst'));
    await tap(tester, find.text('Paste'));
    expect(find.text('A folder cannot go inside itself'), findsOneWidget);
  });

  testWidgets('selects, shows details and shares', (tester) async {
    write('a.txt', 'abc');
    write('b.pdf');
    write('sub/c.txt');
    await open(tester);
    await tap(tester, find.text('Phone'));
    await select(tester, 'a.txt');
    await more(tester, 'Details');
    expect(find.text('3 B (3 bytes)'), findsOneWidget);
    expect(find.text(root.path), findsOneWidget);
    await tap(tester, find.text('Close'));
    await tap(tester, find.byTooltip('Share'));
    expect(system.last.arguments, {
      'paths': [at('a.txt')],
      'mime': 'text/plain',
    });
    await tap(tester, find.text('b.pdf'));
    await tap(tester, find.byTooltip('Share'));
    expect((system.last.arguments as Map)['mime'], '*/*');
    await tap(tester, find.text('sub'));
    await more(tester, 'Details');
    expect(find.text('5 B (5 bytes) in 3 files'), findsOneWidget);
    await tap(tester, find.text('Close'));
    await back(tester);
    await select(tester, 'sub');
    await tap(tester, find.byTooltip('Share'));
    expect(find.text('Unshareable'), findsOneWidget);
    await tap(tester, find.byTooltip('Cancel'));
    await select(tester, 'a.txt');
    await tap(tester, find.text('a.txt'));
    expect(find.byTooltip('Cancel'), findsNothing);
  });

  testWidgets('opens files with other apps', (tester) async {
    write('a.txt');
    write('b.zip');
    await open(tester);
    await tap(tester, find.text('Phone'));
    await tap(tester, find.text('a.txt'));
    expect(system.last.arguments, {'path': at('a.txt'), 'mime': 'text/plain'});
    await tap(tester, find.text('b.zip'));
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    failure = PlatformException(code: 'no_app');
    await tap(tester, find.text('b.zip'));
    await tap(tester, find.text('Open'));
    expect(system.last.arguments, {'path': at('b.zip'), 'mime': 'application/zip'});
    expect(find.text('Unopenable'), findsOneWidget);
  });

  testWidgets('searches a folder and everywhere', (tester) async {
    write('sub/deep/note.txt');
    write('top.txt');
    await open(tester);
    await tap(tester, find.text('Phone'));
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'note');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.textContaining(at('sub/deep')), findsOneWidget);
    expect(find.text('top.txt'), findsNothing);
    await back(tester);
    expect(find.text('top.txt'), findsOneWidget);
    await back(tester);

    await tap(tester, find.byTooltip('Search'));
    expect(find.text('Search'), findsOneWidget);
    // A slip of the finger finds it, and no search is ever empty.
    await tester.enterText(find.byType(TextField), 'nite.txt');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('note.txt'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byType(EntryTile), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'deep');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(ListTile, 'deep'));
    expect(find.text('note.txt'), findsOneWidget);
    await back(tester);
    await back(tester);
    expect(find.text('Phone'), findsOneWidget);
  });

  testWidgets('lists categories, recent and largest files', (tester) async {
    write('small.jpg').setLastModifiedSync(DateTime(2026));
    write('sub/big.jpg', 'xxx').setLastModifiedSync(DateTime(2025));
    write('song.mp3', 'xx').setLastModifiedSync(DateTime(2024));
    await open(tester);
    List<String> shown() =>
        tester.widgetList<EntryTile>(find.byType(EntryTile)).map((tile) => tile.entry.name).toList();
    await tap(tester, find.text('Images'));
    expect(shown(), ['big.jpg', 'small.jpg']);
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'big');
    await tester.pumpAndSettle();
    expect(shown(), ['big.jpg']);
    await back(tester);
    await back(tester);
    await tap(tester, find.text('Recent'));
    expect(shown(), ['small.jpg', 'big.jpg', 'song.mp3']);
    await back(tester);
    await tap(tester, find.text('Largest'));
    expect(shown(), ['big.jpg', 'song.mp3', 'small.jpg']);
  });

  testWidgets('sorts, shows hidden files and a grid', (tester) async {
    write('a.txt', 'xxx');
    write('b.txt');
    write('.hidden');
    write('sub/x.txt');
    await open(tester);
    await tap(tester, find.text('Phone'));
    List<String> shown() =>
        tester.widgetList<EntryTile>(find.byType(EntryTile)).map((tile) => tile.entry.name).toList();
    Future<void> view(String item) async {
      await tap(tester, find.byTooltip('View'));
      await tap(tester, find.text(item));
    }

    expect(shown(), ['sub', 'a.txt', 'b.txt']);
    await view('↕ Size');
    expect(shown(), ['sub', 'a.txt', 'b.txt']);
    await view('↕ Size');
    expect(shown(), ['sub', 'b.txt', 'a.txt']);
    await view('Hidden');
    expect(shown(), contains('.hidden'));
    await view('Grid');
    expect(find.byType(GridView), findsOneWidget);
    await tap(tester, find.text('sub'));
    expect(find.text('x.txt'), findsOneWidget);
  });

  testWidgets('a picture that cannot be read keeps its icon', (tester) async {
    final file = write('bad.jpg', 'not a picture');
    await tester.runAsync(() async {
      await tester.pumpWidget(
        SuiteApp(
          title: 'T',
          home: Material(
            child: EntryTile(
              entry: FileEntry(path: file.path, isFolder: false, size: 1, modified: DateTime(2026)),
              grid: true,
              selected: false,
              location: null,
              onTap: () {},
              onLongPress: () {},
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });

  testWidgets('a running job shows its name and can be stopped', (tester) async {
    final gate = Completer<void>();
    Future<R> held<R>(R Function() work) async {
      await gate.future;
      return work();
    }

    final jobs = FileJobs(run: held)..pick([write('one').path], move: false);
    Directory(at('dst')).createSync();
    final job = jobs.paste(at('dst'));
    await tester.pumpWidget(
      SuiteApp(
        title: 'T',
        home: Scaffold(bottomNavigationBar: JobBar(jobs: jobs, onPaste: null)),
      ),
    );
    expect(find.text('Copying'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    gate.complete();
    expect(await job, isNull);
    expect(Directory(at('dst')).listSync(), isEmpty);
  });

  group('WCAG 2.2 AAA', () {
    testWidgets('the storage page', (tester) async {
      await open(tester);
      await expectWcagAaa(tester);
    });

    testWidgets('a folder: list, grid, menus, search and dialogs', (tester) async {
      write('a.txt', 'abc');
      write('b.zip');
      write('sub/c.txt');
      await open(tester);
      await tap(tester, find.text('Phone'));
      await expectWcagAaa(tester);
      await tap(tester, find.byTooltip('View'));
      await expectWcagAaa(tester);
      // The audit resizes the window under the open menu, so it is opened again.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('View'));
      await tap(tester, find.text('Grid'));
      await expectWcagAaa(tester);
      await tap(tester, find.byTooltip('Folder'));
      await expectWcagAaa(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tap(tester, find.text('b.zip'));
      await expectWcagAaa(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Search'));
      await expectWcagAaa(tester);
      await tester.enterText(find.byType(TextField), 'nothing has this name');
      await tester.pumpAndSettle();
      await expectWcagAaa(tester);
    });

    testWidgets('a selection, its menu, details, delete and the clipboard', (tester) async {
      write('a.txt', 'abc');
      Directory(at('dst')).createSync();
      await open(tester);
      await tap(tester, find.text('Phone'));
      await select(tester, 'a.txt');
      await expectWcagAaa(tester);
      await tap(tester, find.byTooltip('Show menu'));
      await expectWcagAaa(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Show menu'));
      await tap(tester, find.text('Details'));
      await expectWcagAaa(tester);
      await tap(tester, find.text('Close'));
      // Details keeps the selection.
      await tap(tester, find.byTooltip('Delete'));
      await expectWcagAaa(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Copy'));
      await expectWcagAaa(tester);
    });

    testWidgets('a key selects, as a long press does', (tester) async {
      write('a.txt');
      await open(tester);
      await tap(tester, find.text('Phone'));
      Focus.of(tester.element(find.text('a.txt'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cancel'), findsOneWidget);
    });
  });

  for (final grid in [false, true]) {
    testWidgets('a key never lands under the folder button (grid: $grid)', (tester) async {
      SharedPreferences.setMockInitialValues({'grid': grid});
      for (var i = 10; i < 70; i++) {
        write('file$i.txt');
      }
      await open(tester);
      await tap(tester, find.text('Phone'));
      await expectFocusClearOfButton(tester);
    });
  }
}
