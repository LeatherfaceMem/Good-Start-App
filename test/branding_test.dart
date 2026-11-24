import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/branding.dart';
import 'package:good_start/main.dart';
import 'package:good_start/navigation.dart';
import 'package:good_start/session_view.dart';
import 'package:good_start/study.dart';
import 'package:good_start/visuals.dart';
import 'package:lottie/lottie.dart';

class TestStore implements StudyStore {
  @override
  Future<void> reset() async {}
  @override
  Future<void> write(String key, Object? value) async {}
}

void main() {
  testWidgets('More keeps its four study destinations in every language', (
    tester,
  ) async {
    final study = Study(TestStore(), ExamRules({}), [], 'test', {
      'settings': {'onboarded': true},
    });
    addTearDown(study.dispose);
    await tester.pumpWidget(GoodStart(study: study));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-2')));
    await tester.pumpAndSettle();

    for (final (language, titles) in [
      (
        'hy',
        [
          'Իմ առաջադիմությունը',
          'Կրկնել սխալները',
          'Պահպանված հարցեր',
          'Կարգավորումներ',
        ],
      ),
      (
        'ru',
        [
          'Мой прогресс',
          'Повторить ошибки',
          'Сохранённые вопросы',
          'Настройки',
        ],
      ),
      ('en', ['My progress', 'Review mistakes', 'Saved questions', 'Settings']),
    ]) {
      await study.setting('language', language);
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<StudyTile>(find.byType(StudyTile))
            .map((tile) => tile.title),
        titles,
      );
      for (final title in titles) {
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: find.byType(AppBar), matching: find.text(title)),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('translated options preserve canonical answers and bookmarks', (
    tester,
  ) async {
    final armenian = Question({
      'id': 'example',
      'group': 'ABC',
      'language': 'hy',
      'prompt': 'Հայերեն հարց',
      'options': ['Առաջին', 'Երկրորդ'],
      'key': 0,
    });
    final russian = Question({
      ...armenian.data,
      'language': 'ru',
      'prompt': 'Русский вопрос',
      'options': ['Второй', 'Первый'],
      'key': 1,
    });
    final study = Study(
      TestStore(),
      ExamRules({}),
      [armenian],
      'test',
      {
        'settings': {'soundEffects': false, 'haptics': false},
      },
      translations: [
        QuestionTranslation(
          armenian.identity,
          armenian.prompt,
          armenian.options,
          russian,
          [1, 0],
        ),
      ],
    );
    addTearDown(study.dispose);
    final session = await study.begin('Practice', [armenian]);
    await tester.pumpWidget(
      MaterialApp(
        home: SessionView(study: study, session: session),
      ),
    );
    expect(find.text(armenian.prompt), findsOneWidget);

    await study.setting('language', 'ru');
    await tester.pumpAndSettle();
    expect(find.text(russian.prompt), findsOneWidget);
    await tester.tap(find.byKey(const Key('answer-1')));
    await tester.pumpAndSettle();
    expect(session.answers, {0: 0});
    expect(session.correct, 1);
    await tester.tap(find.byKey(const Key('bookmark-question')));
    expect(study.bookmarks, {armenian.identity});

    await study.setting('language', 'en');
    await tester.pumpAndSettle();
    expect(
      find.text('This question is available in Armenian.'),
      findsOneWidget,
    );
    expect(session.questions.single, same(armenian));
    expect(session.correct, 1);
    final selected = tester.widget<GoodStartAnswerOption>(
      find.byKey(const Key('answer-0')),
    );
    expect(selected.chosen, isTrue);
  });

  testWidgets('privacy opens an offline copy in the active language', (
    tester,
  ) async {
    const base = 'https://leatherfacemem.github.io/good-start-legal/';
    final study = Study(
      TestStore(),
      ExamRules({}),
      [],
      'test',
      {},
      school: {
        'privacyUrl': '${base}privacy/',
        'supportUrl': '${base}support/',
      },
    );
    addTearDown(study.dispose);
    for (final (locale, path) in [('hy', ''), ('ru', 'ru/'), ('en', 'en/')]) {
      await study.setting('language', locale);
      expect(
        legalPageUrl(study, 'privacyUrl').toString(),
        '$base${path}privacy/',
      );
      expect(
        legalPageUrl(study, 'supportUrl').toString(),
        '$base${path}support/',
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPrivacy(context, Words(study)),
              child: const Text('Policy'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Policy'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.textContaining('stored on your device'), findsOneWidget);
    expect(find.text('Open online'), findsOneWidget);
  });

  testWidgets('Topics exposes first aid and the psychological empty state', (
    tester,
  ) async {
    final firstAid = Question({
      'id': 'test-aid',
      'group': 'ABC',
      'language': 'hy',
      'section': 'firstAid',
      'options': ['A', 'B'],
      'key': 0,
      'verified': true,
      'verificationReference': 'Test fixture',
    });
    final study = Study(
      TestStore(),
      ExamRules({}),
      [firstAid],
      'test',
      {
        'settings': {'group': 'DT', 'licenseCategory': 'D1'},
      },
    );
    final preparing = ValueNotifier<String?>(null);
    addTearDown(study.dispose);
    addTearDown(preparing.dispose);
    List<Question>? started;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Catalog(
            study: study,
            start: (_, questions) async {
              started = questions;
            },
            startPractice: (_) {},
            topics: true,
            onMode: (_) {},
            preparing: preparing,
            onExam: () {},
          ),
        ),
      ),
    );
    expect(find.byType(GoodStartTestCard), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('first-aid-topic')));
    expect(started, [firstAid]);
    await tester.tap(find.byKey(const Key('psychological-topic')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: GroupPicker(study: study)),
      ),
    );
    final category = tester.widget<DropdownButton<String>>(
      find.byKey(const Key('license-category')),
    );
    expect(category.items!.map((item) => item.value), [
      'A',
      'AM',
      'A1',
      'B',
      'B1',
      'C',
      'C1',
    ]);
    expect(category.value, 'B');
    expect(study.settings['group'], 'DT');
  });

  testWidgets(
    'pending work uses a repeating car and removes it on completion',
    (tester) async {
      await tester.runAsync(() => AssetLottie(carAsset).load());
      final pending = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FutureBuilder(
              future: pending.future,
              builder: (context, snapshot) =>
                  snapshot.connectionState == ConnectionState.done
                  ? const Text('Ready')
                  : const GoodStartLoading(label: 'Բեռնվում է…'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.widget<LottieBuilder>(find.byType(LottieBuilder)).repeat,
        isTrue,
      );
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(GoodStartLoading), findsOneWidget);
      pending.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byType(GoodStartLoading), findsNothing);
      expect(find.text('Ready'), findsOneWidget);
    },
  );

  testWidgets(
    'cold splash completes the car composition before the logo reveal',
    (tester) async {
      final composition = await tester.runAsync(
        () => AssetLottie(carAsset).load(),
      );
      expect(composition!.duration, const Duration(milliseconds: 2780));
      var completions = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: GoodStartSplashScreen(onComplete: () => completions++),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(GoodStartAnimatedLogo), findsNothing);
      expect(completions, 0);
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump();
      expect(find.byType(GoodStartAnimatedLogo), findsOneWidget);
      double subtitleOpacity() => tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.text('Ավտոդպրոց'),
              matching: find.byType(Opacity),
            ),
          )
          .map((widget) => widget.opacity)
          .reduce((outer, inner) => outer * inner);
      await tester.pump(const Duration(milliseconds: 1050));
      expect(subtitleOpacity(), 0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(subtitleOpacity(), greaterThan(0));
      expect(completions, 0);
      await tester.pump(const Duration(milliseconds: 600));
      expect(subtitleOpacity(), 1);
      expect(completions, 0);
      await tester.pumpAndSettle();
      expect(completions, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(completions, 1);
    },
  );

  testWidgets('small layout and reduced motion expose the three destinations', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 510));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final data = Study(
      TestStore(),
      ExamRules({
        'groups': {
          'ABC': ['A', 'B'],
          'DT': ['D', 'T'],
        },
        'sections': {'traffic': 20},
        'psychological': 3,
        'seconds': 1800,
        'pass': 18,
      }),
      [],
      'blank',
      {
        'settings': {'onboarded': true},
      },
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          disableAnimations: true,
          textScaler: TextScaler.linear(1.5),
        ),
        child: GoodStart(study: data),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GoodStartSplashScreen), findsNothing);
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    final home = find.byWidgetPredicate((w) {
      final key = w.key;
      return w is ListView && key is PageStorageKey && key.value == 'home';
    });
    final primary = find.byKey(const Key('open-practice'));
    await tester.scrollUntilVisible(
      primary,
      120,
      scrollable: find.descendant(of: home, matching: find.byType(Scrollable)),
    );
    expect(primary.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('numbered catalog uses A/B/C source order and actual counts', (
    tester,
  ) async {
    Question official(String category, int group, int number) => Question({
      'id': '$category-g$group-q$number',
      'language': 'hy',
      'group': category,
      'number': number,
      'topic': 'Traffic',
      'section': 'traffic',
      'source':
          'https://roadpolice.am/exam/${category.toLowerCase()}/hy/$group.pdf',
    });
    final study = Study(
      TestStore(),
      ExamRules({
        'groups': {
          'ABC': ['A', 'B', 'C'],
          'DT': ['D', 'T'],
        },
      }),
      [official('ABC', 10, 2), official('ABC', 10, 1), official('DT', 4, 1)],
      'test',
      {},
    );
    final preparing = ValueNotifier<String?>(null);
    addTearDown(study.dispose);
    addTearDown(preparing.dispose);
    List<Question>? started;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: study,
            builder: (context, child) => Catalog(
              study: study,
              start: (_, questions) async {
                started = questions;
              },
              startPractice: (test) => started = test.questions,
              topics: false,
              onMode: (_) {},
              preparing: preparing,
              onExam: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Թեստ 1'), findsOneWidget);
    expect(find.text('A, B, C • 2 հարց'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    await tester.ensureVisible(find.text('Թեստ 1'));
    await tester.tap(find.text('Թեստ 1'));
    expect(started?.map((question) => question.officialNumber), [1, 2]);
    await study.setting('group', 'DT');
    await tester.pumpAndSettle();
    expect(find.text('Թեստ 1'), findsOneWidget);
    expect(find.text('Թեստ 2'), findsNothing);
  });

  testWidgets('tablet settings and offline policy fit in all study languages', (
    tester,
  ) async {
    final study = Study(TestStore(), ExamRules({}), [], 'test', {});
    addTearDown(study.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: SettingsPage(study: study)));
    for (final size in [const Size(1032, 1376), const Size(1376, 1032)]) {
      await tester.binding.setSurfaceSize(size);
      for (final (code, title) in [
        ('hy', 'Գաղտնիության քաղաքականություն'),
        ('ru', 'Политика конфиденциальности'),
        ('en', 'Privacy Policy'),
      ]) {
        await study.setting('language', code);
        await tester.pumpAndSettle();
        final policy = find.text(title);
        await tester.ensureVisible(policy);
        await tester.tap(policy);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.textContaining('goodstartcontact@gmail.com'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
      }
    }
  });
}
