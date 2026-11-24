import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'navigation.dart';
import 'study.dart';
import 'visuals.dart';

class SessionView extends StatefulWidget {
  const SessionView({super.key, required this.study, required this.session});
  final Study study;
  final Session session;
  @override
  State<SessionView> createState() => _SessionViewState();
}

class _SessionViewState extends State<SessionView> {
  Session get session => widget.session;
  Study get study => widget.study;
  Words get t => Words(study);
  Timer? timer;
  bool finishing = false;
  int? displayedSeconds;
  int get remaining => math.max(
    0,
    ((session.deadline?.difference(DateTime.now()).inMilliseconds ?? 0) / 1000)
        .ceil(),
  );
  int get accessible =>
      session.screeningPassed ? session.questions.length : session.screening;

  @override
  void initState() {
    super.initState();
    if (!session.exam) return;
    unawaited(study.answerSounds.stop());
    timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final seconds = remaining;
      if (seconds == 0) {
        finish();
      } else if (mounted && displayedSeconds != seconds) {
        setState(() => displayedSeconds = seconds);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    unawaited(study.answerSounds.stop(owner: this));
    super.dispose();
  }

  Future<void> finish() async {
    if (finishing || !mounted) return;
    setState(() => finishing = true);
    timer?.cancel();
    unawaited(study.answerSounds.stop(owner: this));
    await study.complete(session);
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    navigator.popUntil((candidate) => identical(candidate, route));
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ResultPage(study: study, session: session),
      ),
    );
  }

  void move(int index) {
    if (index < 0 || index >= accessible || finishing) return;
    setState(() => session.index = index);
    unawaited(study.save(session));
  }

  void choose(int index) {
    if (finishing ||
        session.screeningLocked && session.index < session.screening ||
        !session.exam && session.answers.containsKey(session.index)) {
      return;
    }
    if (session.exam && remaining == 0) {
      finish();
      return;
    }
    setState(() => session.answers[session.index] = index);
    if (study.haptics) HapticFeedback.selectionClick();
    if (!session.exam && study.soundEffects) {
      final correct = index == session.questions[session.index].key;
      unawaited(study.answerSounds.play(this, correct: correct));
    }
    unawaited(study.save(session));
  }

  Future<void> submitScreening() async {
    if (!session.screeningReady || finishing) return;
    if (remaining == 0) {
      await finish();
      return;
    }
    setState(session.submitScreening);
    if (!session.screeningPassed) {
      await finish();
    } else {
      await study.save(session);
    }
  }

  Future<void> overview() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Section(
                t('Հարցերի ցանկ', 'Список вопросов', 'Question overview'),
              ),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  for (var i = 0; i < accessible; i++)
                    ChoiceChip(
                      label: Text(
                        '${i + 1}${session.answers.containsKey(i) ? ' ✓' : ''}',
                      ),
                      selected: i == session.index,
                      onSelected: (_) => Navigator.pop(context, i),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) move(selected);
  }

  Future<void> submit() async {
    if (await confirm(
          context,
          t(
            'Ավարտե՞լ այս փորձը։',
            'Завершить эту попытку?',
            'Submit this attempt?',
          ),
          t('Ավարտել', 'Завершить', 'Submit'),
        ) &&
        mounted) {
      await finish();
    }
  }

  Widget diagram(String asset) {
    final label = t('Մեծացնել գծապատկերը', 'Увеличить схему', 'Zoom diagram');
    void open() {
      showDialog<void>(
        context: context,
        useSafeArea: false,
        builder: (context) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: SafeArea(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 52),
                      child: InteractiveViewer(
                        maxScale: 6,
                        child: SizedBox.expand(
                          child: Image.asset(asset, fit: BoxFit.contain),
                        ),
                      ),
                    ),
                  ),
                  const Positioned(
                    top: 4,
                    right: 8,
                    child: CloseButton(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: open,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.min(MediaQuery.sizeOf(context).height * .42, 420),
            ),
            child: Image.asset(
              asset,
              fit: BoxFit.contain,
              semanticLabel: label,
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            key: const Key('expand-diagram'),
            onPressed: open,
            tooltip: label,
            icon: const Icon(Icons.fullscreen_rounded),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: study,
    builder: (context, _) => buildSession(context),
  );

  Widget buildSession(BuildContext context) {
    final canonical = session.questions[session.index];
    final translation = study.translationOf(canonical);
    final question = translation?.question ?? canonical;
    final image = study.questionImage(question);
    final saved = session.answers[session.index];
    final selected = saved == null
        ? null
        : translation?.optionOrder.indexOf(saved) ?? saved;
    final feedback = !session.exam && selected != null;
    final correct = selected == question.key;
    final end = session.index == accessible - 1;
    final screeningBoundary = session.screeningBoundary;
    final locked = session.screeningLocked && session.index < session.screening;
    final scheme = Theme.of(context).colorScheme;
    final seconds = remaining;
    final time =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          session.exam
              ? practiceExamTitle(t)
              : switch (session.testNumber) {
                  final number? => practiceTitle(t, number),
                  null => session.label,
                },
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            key: const Key('question-overview'),
            onPressed: overview,
            icon: const Icon(Icons.grid_view_outlined),
            tooltip: t('Հարցերի ցանկ', 'Список вопросов', 'Question overview'),
          ),
          if (session.exam)
            IconButton(
              onPressed: finishing ? null : submit,
              icon: const Icon(Icons.flag_outlined),
              tooltip: t('Ավարտել', 'Завершить', 'Submit'),
            ),
          if (!session.exam)
            IconButton(
              key: const Key('bookmark-question'),
              onPressed: () async {
                await study.bookmark(canonical);
                if (mounted) setState(() {});
              },
              icon: Icon(
                study.bookmarks.contains(canonical.identity)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
              ),
              tooltip: t('Էջանիշ', 'Закладка', 'Bookmark'),
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (session.exam)
              Container(
                key: const Key('exam-timer'),
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 650),
                margin: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  time,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: motion(context),
                child: StudyPage(
                  key: ValueKey(question.identity),
                  children: [
                    if (question.fixture)
                      Text(
                        t.demo,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (question.instructional)
                      Text(
                        t.primer,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (question.language == 'hy' && study.language != 'hy')
                      Text(
                        t.armenianQuestion,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (session.index < session.screening)
                      Text(
                        t(
                          'Հոգեբանական փուլ',
                          'Психологический этап',
                          'Screening stage',
                        ),
                      ),
                    if (session.customExam &&
                        session.index == session.screening)
                      Text(
                        t(
                          'Հոգեբանական փուլն անցած է։ Սկսվում է տեսական մասը։',
                          'Психологический этап пройден. Начинается теория.',
                          'Psychological stage passed. Driving theory begins.',
                        ),
                      ),
                    if (session.customExam &&
                        session.index == session.questions.length - 1)
                      Text(
                        t('Առաջին օգնություն', 'Первая помощь', 'First aid'),
                      ),
                    if (question.data['sourceProvider']
                        case final String provider)
                      Text(
                        t(
                          'Ուսումնական վարժանք • $provider',
                          'Учебное упражнение • $provider',
                          'Educational practice • $provider',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    GoodStartQuestionCard(
                      prompt: question.prompt,
                      diagram: image == null ? null : diagram(image),
                      answers: [
                        for (final (i, option) in question.options.indexed)
                          GoodStartAnswerOption(
                            key: Key('answer-$i'),
                            marker: question.officialGroup != null
                                ? '${i + 1}'
                                : String.fromCharCode(65 + i),
                            label: option,
                            chosen: selected == i,
                            status: feedback && i == question.key
                                ? 1
                                : feedback && i == selected
                                ? -1
                                : 0,
                            onTap: feedback || finishing || locked
                                ? null
                                : () =>
                                      choose(translation?.optionOrder[i] ?? i),
                          ),
                      ],
                    ),
                    if (feedback)
                      Semantics(
                        liveRegion: true,
                        child: StudyTile(
                          key: const Key('answer-feedback'),
                          icon: correct
                              ? Icons.check_circle_outline
                              : Icons.info_outline,
                          title: correct
                              ? t('Ճիշտ պատասխան', 'Верно', 'Correct answer')
                              : t(
                                  'Սխալ պատասխան',
                                  'Неверно',
                                  'Incorrect answer',
                                ),
                          subtitle: question.explanation,
                        ),
                      ),
                    if (feedback &&
                        question.source != null &&
                        question.verificationReference != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => openExternal(
                            context,
                            t,
                            Uri.parse(question.source!),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: Text(question.verificationReference!),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Material(
        color: scheme.surface,
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 650),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: GoodStartProgressIndicator(
                          value: (session.index + 1) / session.questions.length,
                          height: 6,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${session.index + 1} / ${session.questions.length}',
                        key: const Key('question-counter'),
                        style: TextStyle(color: scheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      IconButton.outlined(
                        icon: const Icon(Icons.arrow_back),
                        onPressed: session.index == 0 || finishing
                            ? null
                            : () => move(session.index - 1),
                        tooltip: t('Նախորդը', 'Назад', 'Previous'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          key: const Key('session-next'),
                          onPressed:
                              finishing ||
                                  screeningBoundary && !session.screeningReady
                              ? null
                              : screeningBoundary
                              ? submitScreening
                              : end
                              ? submit
                              : () => move(session.index + 1),
                          child: Text(
                            screeningBoundary
                                ? t(
                                    'Ավարտել հոգեբանական փուլը',
                                    'Завершить психологический этап',
                                    'Submit psychological stage',
                                  )
                                : end
                                ? t('Ավարտել', 'Завершить', 'Submit')
                                : t(
                                    'Հաջորդ հարցը',
                                    'Следующий вопрос',
                                    'Next question',
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GoodStartAnswerOption extends StatelessWidget {
  const GoodStartAnswerOption({
    super.key,
    required this.marker,
    required this.label,
    required this.chosen,
    required this.status,
    required this.onTap,
  });
  final int status;
  final String marker, label;
  final bool chosen;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = status == 1
        ? (dark ? const Color(0xFF78E5AA) : const Color(0xFF17643C))
        : status == -1
        ? colors.error
        : brandOrange;
    final highlighted = chosen || status != 0;
    final radius = BorderRadius.circular(17);
    return Semantics(
      button: true,
      selected: chosen,
      child: GoodStartPress(
        enabled: onTap != null,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: AnimatedContainer(
              duration: motion(context),
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: highlighted
                    ? Color.alphaBlend(
                        accent.withValues(alpha: .10),
                        colors.surface,
                      )
                    : colors.surface,
                border: Border.all(
                  color: highlighted ? accent : colors.outlineVariant,
                ),
                borderRadius: radius,
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: highlighted
                        ? accent
                        : colors.surfaceContainerHighest,
                    foregroundColor: highlighted
                        ? (ThemeData.estimateBrightnessForColor(accent) ==
                                  Brightness.light
                              ? Colors.black
                              : Colors.white)
                        : colors.onSurface,
                    child: Text(marker),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                  if (status != 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 7),
                      child: Icon(
                        status == 1
                            ? Icons.check_circle_outline
                            : Icons.cancel_outlined,
                        color: accent,
                        size: 20,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ResultPage extends StatefulWidget {
  const ResultPage({super.key, required this.study, required this.session});
  final Study study;
  final Session session;
  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  bool wrongOnly = false;
  bool restarting = false;
  Study get study => widget.study;
  Session get session => widget.session;

  Future<void> retry(
    List<Question> questions, {
    bool exam = false,
    bool sameTest = false,
  }) async {
    if (questions.isEmpty ||
        restarting ||
        exam && !study.demo && !study.mockExam.ready) {
      return;
    }
    setState(() => restarting = true);
    try {
      final t = Words(study);
      final test = sameTest
          ? PracticeTest(session.version, session.testNumber!, questions)
          : null;
      final draft = test == null ? null : study.practiceDraft(test.id);
      PracticeChoice? choice;
      if (draft != null) {
        choice = await resumePracticeDialog(context, t);
        if (choice == null || !mounted) return;
      }
      if (test == null &&
          study.active != null &&
          !await confirm(
            context,
            Words(study)(
              'Փոխարինե՞լ ընթացիկ փորձը։',
              'Заменить текущую попытку?',
              'Replace the current attempt?',
            ),
            Words(study)('Սկսել նորը', 'Начать заново', 'Start new'),
          )) {
        return;
      }
      final result = test != null
          ? choice == PracticeChoice.resume
                ? draft!
                : await study.beginPractice(test, session.label, replace: draft)
          : exam && !study.demo
          ? await study.beginMockExam(practiceExamTitle(t))
          : await study.begin(
              exam
                  ? session.label
                  : t('Կրկնություն', 'Повторение', 'Review practice'),
              questions,
              exam: exam,
            );
      if (mounted && result != null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => SessionView(study: study, session: result),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => restarting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: study,
    builder: (context, _) => buildResults(context),
  );

  Widget buildResults(BuildContext context) {
    final t = Words(study);
    final total = session.questions.length - session.screening;
    final rate = session.correct / total;
    final wrong = [
      for (final (i, q) in session.questions.indexed)
        if (session.answers[i] != null && session.answers[i] != q.key) q,
    ];
    final title = session.exam
        ? session.passed
              ? t('Քննությունը հանձնված է', 'Экзамен сдан', 'Exam passed')
              : t(
                  'Քննությունը չի հանձնվել',
                  'Экзамен не сдан',
                  'Exam not passed',
                )
        : t(
            'Վարժությունն ավարտված է',
            'Тренировка завершена',
            'Practice complete',
          );
    final duration = session.elapsed;
    final custom = session.customExam;
    final answered = custom
        ? session.answers.length
        : session.correct + session.wrong;
    final correctCount = custom ? session.totalCorrect : session.correct;
    final incorrectCount = answered - correctCount;
    return Scaffold(
      appBar: AppBar(title: Text(t('Արդյունքներ', 'Результаты', 'Results'))),
      body: SafeArea(
        top: false,
        child: StudyPage(
          children: [
            RoadCard(
              child: Padding(
                padding: const EdgeInsets.all(21),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: MediaQuery.disableAnimationsOf(context)
                            ? rate
                            : 0,
                        end: rate,
                      ),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 680),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => SizedBox.square(
                        dimension: 108,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: CircularProgressIndicator(
                                value: value,
                                strokeWidth: 7,
                                color: session.passed
                                    ? const Color(0xFF78E5AA)
                                    : brandOrange,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                            Text(
                              '${(value * 100).round()}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 17),
                    Text(
                      title,
                      key: const Key('result-title'),
                      style: const TextStyle(
                        fontSize: 23,
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${session.correct} / $total • ${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}',
                    ),
                    if (custom)
                      Text(
                        t(
                          'Good Start-ի փորձնական արդյունք',
                          'Учебный результат Good Start',
                          'Good Start practice result',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (custom)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(17),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t(
                          'Հոգեբանական փուլ',
                          'Психологический этап',
                          'Psychological stage',
                        ),
                      ),
                      Text(switch (session.screeningStatus) {
                        ScreeningStatus.passed => t(
                          'Անցած է՝ 3/3',
                          'Пройден: 3/3',
                          'Passed · 3/3',
                        ),
                        ScreeningStatus.failed => t(
                          'Քննությունն ավարտվեց հոգեբանական փուլում։ Անհրաժեշտ էր 3 ճիշտ պատասխան։',
                          'Экзамен завершён на психологическом этапе. Требовались 3 верных ответа.',
                          'The exam ended at the psychological stage. All 3 answers had to be correct.',
                        ),
                        ScreeningStatus.pending => t(
                          'Փուլը չի ավարտվել։',
                          'Этап не завершён.',
                          'Stage incomplete.',
                        ),
                      }),
                      const SizedBox(height: 8),
                      Text(
                        t(
                          'Տեսական հարցեր՝ ${session.theoryCorrect}/${total - 1}',
                          'Теория: ${session.theoryCorrect}/${total - 1}',
                          'Theory · ${session.theoryCorrect}/${total - 1}',
                        ),
                      ),
                      Text(
                        '${t('Առաջին օգնություն', 'Первая помощь', 'First aid')} · ${session.firstAidCorrect
                            ? t('Ճիշտ', 'Верно', 'Correct')
                            : session.answers.containsKey(session.questions.length - 1)
                            ? t('Սխալ', 'Неверно', 'Incorrect')
                            : t('Անպատասխան', 'Без ответа', 'Unanswered')}',
                      ),
                    ],
                  ),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(17),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    Metric(
                      '$answered',
                      t('Պատասխանված', 'Отвечено', 'Answered'),
                    ),
                    Metric('$correctCount', t('Ճիշտ', 'Верно', 'Correct')),
                    Metric(
                      '$incorrectCount',
                      t('Սխալ', 'Неверно', 'Incorrect'),
                    ),
                    Metric(
                      '${custom ? session.questions.length - answered : session.unanswered}',
                      t('Անպատասխան', 'Без ответа', 'Unanswered'),
                    ),
                  ],
                ),
              ),
            ),
            FilledButton.icon(
              onPressed:
                  restarting ||
                      session.exam && !study.demo && !study.mockExam.ready
                  ? null
                  : () {
                      final first = session.questions.first;
                      final questions = session.exam && study.demo
                          ? study.examQuestions(
                              inLanguage: first.language,
                              inGroup: first.group,
                            )
                          : session.questions;
                      retry(
                        questions,
                        exam: session.exam,
                        sameTest: session.testId != null,
                      );
                    },
              icon: const Icon(Icons.refresh),
              label: Text(t('Փորձել կրկին', 'Повторить', 'Retry')),
            ),
            if (wrong.isNotEmpty)
              OutlinedButton(
                onPressed: restarting ? null : () => retry(wrong),
                child: Text(
                  t(
                    'Վարժվել սխալներով',
                    'Работа над ошибками',
                    'Practice mistakes',
                  ),
                ),
              ),
            Section(
              t('Պատասխանների դիտում', 'Разбор ответов', 'Answer review'),
            ),
            FilterChip(
              label: Text(
                t('Միայն սխալները', 'Только ошибки', 'Incorrect only'),
              ),
              selected: wrongOnly,
              onSelected: (value) => setState(() => wrongOnly = value),
            ),
            for (final (i, canonical) in session.questions.indexed)
              if ((!custom ||
                      session.screeningPassed ||
                      i < session.screening) &&
                  (!wrongOnly ||
                      session.answers[i] != null &&
                          session.answers[i] != canonical.key))
                answerReview(t, i, canonical),
          ],
        ),
      ),
    );
  }

  Widget answerReview(Words t, int i, Question canonical) {
    final translation = study.translationOf(canonical);
    final q = translation?.question ?? canonical;
    final saved = session.answers[i];
    final selected = saved == null
        ? null
        : translation?.optionOrder.indexOf(saved) ?? saved;
    return Card(
      child: ExpansionTile(
        leading: Icon(
          selected == null
              ? Icons.remove_circle_outline
              : selected == q.key
              ? Icons.check_circle_outline
              : Icons.cancel_outlined,
        ),
        title: Text(q.prompt),
        subtitle: q.language == 'hy' && study.language != 'hy'
            ? Text(t.armenianQuestion)
            : null,
        children: [
          ListTile(
            title: Text(t('Քո պատասխանը', 'Твой ответ', 'Your answer')),
            subtitle: Text(selected == null ? '—' : q.options[selected]),
          ),
          ListTile(
            title: Text(
              t('Ճիշտ պատասխանը', 'Правильный ответ', 'Correct answer'),
            ),
            subtitle: Text(q.options[q.key]),
          ),
          if (q.explanation case final explanation?)
            ListTile(subtitle: Text(explanation)),
        ],
      ),
    );
  }
}
