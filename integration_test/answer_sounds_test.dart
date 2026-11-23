import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/answer_sounds.dart';
import 'package:good_start/navigation.dart';
import 'package:good_start/session_view.dart';
import 'package:good_start/study.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

import 'galaxy_test.dart' show OfflineHttp;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'native answer sounds play once and honor mode and SQLite setting',
    (tester) async {
      HttpOverrides.global = OfflineHttp();
      addTearDown(() => HttpOverrides.global = null);
      final name = 'answer_sounds_${DateTime.now().microsecondsSinceEpoch}.db';
      final loaded = await SqliteStore.load(
        databaseName: name,
        testFixtures: true,
      );
      final storage = loaded.store as SqliteStore;
      final player = AudioPlayer();
      final sounds = AnswerSounds(createPlayer: () => player);
      final study = Study(
        storage,
        loaded.rules,
        loaded.questions,
        loaded.version,
        {
          'settings': {'language': 'en', 'haptics': false},
        },
        demo: true,
        answerSounds: sounds,
      );
      final played = <String>[];
      final states = <PlayerState>[];
      var completed = 0;
      final playing = player.onPlayerStateChanged.listen((state) {
        states.add(state);
        if (state == PlayerState.playing) {
          played.add((player.source as AssetSource).path);
        }
      });
      final completions = player.onPlayerComplete.listen((_) => completed++);
      addTearDown(() async {
        await playing.cancel();
        await completions.cancel();
        study.dispose();
        loaded.dispose();
        if (storage.db.isOpen) await storage.db.close();
        await deleteDatabase('${await getDatabasesPath()}/$name');
      });

      final questions = study.catalog;
      Finder key(String name) => find.byKey(Key(name));
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> waitForCompletion(int count) async {
        for (var i = 0; i < 40 && completed < count; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(completed, count);
      }

      Future<void> showSession(Session session) async {
        await tester.pumpWidget(
          MaterialApp(
            home: SessionView(
              key: ValueKey(session.id),
              study: study,
              session: session,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      const correct = 'sounds/correct.mp3';
      const incorrect = 'sounds/incorrect.mp3';
      expect(study.soundEffects, isTrue);
      final practice = await study.begin('Practice', questions);
      await showSession(practice);
      final correctAnswer = key('answer-${questions.first.key}');
      await tap(correctAnswer);
      await waitForCompletion(1);
      expect(played, [correct]);
      expect(key('answer-feedback'), findsOneWidget);
      await tester.tap(correctAnswer, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tap(key('session-next'));
      await tap(find.byTooltip('Previous'));
      expect(key('answer-feedback'), findsOneWidget);
      expect(played, [correct]);

      await tap(key('session-next'));
      final second = questions[1];
      await tap(key('answer-${(second.key + 1) % second.options.length}'));
      await waitForCompletion(2);
      expect(played, [correct, incorrect]);
      expect(find.text('Incorrect answer'), findsOneWidget);

      final stateOffset = states.length;
      final rapidOwner = Object();
      await Future.wait([
        sounds.play(rapidOwner, correct: true),
        sounds.play(rapidOwner, correct: false),
      ]);
      await tester.pumpAndSettle();
      final rapid = states.skip(stateOffset).toList();
      final firstStart = rapid.indexOf(PlayerState.playing);
      final nextStart = rapid.lastIndexOf(PlayerState.playing);
      expect(nextStart, greaterThan(firstStart));
      expect(
        rapid.sublist(firstStart + 1, nextStart),
        contains(PlayerState.stopped),
      );
      expect(played, [correct, incorrect, correct, incorrect]);

      final exam = await study.begin('Exam', questions, exam: true);
      await showSession(exam);
      await tap(correctAnswer);
      expect(key('answer-feedback'), findsNothing);
      expect(played, hasLength(4));
      expect(player.state, PlayerState.stopped);

      await tester.pumpWidget(MaterialApp(home: SettingsPage(study: study)));
      await tester.pumpAndSettle();
      await tap(key('sound-effects'));
      expect(
        tester.widget<SwitchListTile>(key('sound-effects')).value,
        isFalse,
      );
      final silentPractice = await study.begin('Silent practice', questions);
      await showSession(silentPractice);
      await tap(correctAnswer);
      expect(key('answer-feedback'), findsOneWidget);
      expect(played, hasLength(4));

      await tester.pumpWidget(const SizedBox.shrink());
      await storage.db.close();
      final reopened = await SqliteStore.load(
        databaseName: name,
        testFixtures: true,
      );
      expect(reopened.soundEffects, isFalse);
      expect(reopened.active!.answers, {0: questions.first.key});
      await tester.pumpWidget(MaterialApp(home: SettingsPage(study: reopened)));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(key('sound-effects')).value,
        isFalse,
      );
      await tap(key('sound-effects'));
      expect(tester.widget<SwitchListTile>(key('sound-effects')).value, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      reopened.dispose();
      await (reopened.store as SqliteStore).db.close();
      expect(tester.takeException(), isNull);
    },
  );
}
