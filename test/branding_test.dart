import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/branding.dart';
import 'package:good_start/main.dart';
import 'package:good_start/study.dart';
import 'package:lottie/lottie.dart';

class TestStore implements StudyStore {
  @override
  Future<void> reset() async {}
  @override
  Future<void> write(String key, Object? value) async {}
}

void main() {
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
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      expect(find.byType(GoodStartAnimatedLogo), findsOneWidget);
      expect(find.text('Ավտոդպրոց'), findsOneWidget);
      expect(completions, 0);
      await tester.pumpAndSettle();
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
}
