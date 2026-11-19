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
    super.dispose();
  }

  Future<void> finish() async {
    if (finishing || !mounted) return;
    setState(() => finishing = true);
    timer?.cancel();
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
        !session.exam && session.answers.containsKey(session.index)) {
      return;
    }
    if (session.exam && remaining == 0) {
      finish();
      return;
    }
    setState(() => session.answers[session.index] = index);
    if (study.haptics) HapticFeedback.selectionClick();
    unawaited(study.save(session));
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

  @override
  Widget build(BuildContext context) {
    final question = session.questions[session.index];
    final selected = session.answers[session.index];
    final feedback = !session.exam && selected != null;
    final correct = selected == question.key;
    final end = session.index == accessible - 1;
    final scheme = Theme.of(context).colorScheme;
    final seconds = remaining;
    final time =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(session.label, overflow: TextOverflow.ellipsis),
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
                await study.bookmark(question);
                if (mounted) setState(() {});
              },
              icon: Icon(
                study.bookmarks.contains(question.identity)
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
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 3),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t(
                            'Հարց ${session.index + 1} / ${session.questions.length}',
                            'Вопрос ${session.index + 1} / ${session.questions.length}',
                            'Question ${session.index + 1} / ${session.questions.length}',
                          ),
                        ),
                      ),
                      if (session.exam)
                        Chip(
                          key: const Key('exam-timer'),
                          avatar: const Icon(Icons.timer_outlined, size: 17),
                          label: Text(time),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GoodStartProgressIndicator(
                    value: (session.index + 1) / session.questions.length,
                    height: 6,
                  ),
                ],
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
                    if (session.index < session.screening)
                      Text(
                        t(
                          'Հոգեբանական փուլ',
                          'Психологический этап',
                          'Screening stage',
                        ),
                      ),
                    GoodStartQuestionCard(
                      prompt: question.prompt,
                      diagram: question.image == null
                          ? null
                          : InkWell(
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (context) => Dialog(
                                  child: Stack(
                                    alignment: Alignment.topRight,
                                    children: [
                                      InteractiveViewer(
                                        maxScale: 6,
                                        child: Image.asset(
                                          question.image!,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                      CloseButton(
                                        onPressed: () => Navigator.pop(context),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 225,
                                ),
                                child: Image.asset(
                                  question.image!,
                                  fit: BoxFit.contain,
                                  semanticLabel: t(
                                    'Մեծացնել գծապատկերը',
                                    'Увеличить схему',
                                    'Zoom diagram',
                                  ),
                                ),
                              ),
                            ),
                    ),
                    for (final (i, option) in question.options.indexed)
                      GoodStartAnswerOption(
                        key: Key('answer-$i'),
                        index: i,
                        label: option,
                        chosen: selected == i,
                        status: feedback && i == question.key
                            ? 1
                            : feedback && i == selected
                            ? -1
                            : 0,
                        onTap: feedback || finishing ? null : () => choose(i),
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
          child: Row(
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
                  onPressed: finishing
                      ? null
                      : end
                      ? submit
                      : () => move(session.index + 1),
                  child: Text(
                    end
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
        ),
      ),
    );
  }
}

class GoodStartAnswerOption extends StatelessWidget {
  const GoodStartAnswerOption({
    super.key,
    required this.index,
    required this.label,
    required this.chosen,
    required this.status,
    required this.onTap,
  });
  final int index, status;
  final String label;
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
                    child: Text(String.fromCharCode(65 + index)),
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

  Future<void> retry(List<Question> questions, {bool exam = false}) async {
    if (questions.isEmpty || restarting) return;
    setState(() => restarting = true);
    try {
      if (study.active != null &&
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
      final t = Words(study);
      final result = await study.begin(
        exam
            ? session.label
            : t('Կրկնություն', 'Повторение', 'Review practice'),
        questions,
        exam: exam,
      );
      if (mounted) {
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
  Widget build(BuildContext context) {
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
                    Metric('${session.correct}', t('Ճիշտ', 'Верно', 'Correct')),
                    Metric(
                      '${session.wrong}',
                      t('Սխալ', 'Неверно', 'Incorrect'),
                    ),
                    Metric(
                      '${session.unanswered}',
                      t('Անպատասխան', 'Без ответа', 'Unanswered'),
                    ),
                  ],
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: restarting
                  ? null
                  : () {
                      final first = session.questions.first;
                      final questions = session.exam
                          ? study.examQuestions(
                              inLanguage: first.language,
                              inGroup: first.group,
                            )
                          : session.questions;
                      retry(questions, exam: session.exam);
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
            for (final (i, q) in session.questions.indexed)
              if (!wrongOnly ||
                  session.answers[i] != null && session.answers[i] != q.key)
                Card(
                  child: ExpansionTile(
                    leading: Icon(
                      session.answers[i] == null
                          ? Icons.remove_circle_outline
                          : session.answers[i] == q.key
                          ? Icons.check_circle_outline
                          : Icons.cancel_outlined,
                    ),
                    title: Text(q.prompt),
                    children: [
                      ListTile(
                        title: Text(
                          t('Քո պատասխանը', 'Твой ответ', 'Your answer'),
                        ),
                        subtitle: Text(
                          session.answers[i] == null
                              ? '—'
                              : q.options[session.answers[i]!],
                        ),
                      ),
                      ListTile(
                        title: Text(
                          t(
                            'Ճիշտ պատասխանը',
                            'Правильный ответ',
                            'Correct answer',
                          ),
                        ),
                        subtitle: Text(q.options[q.key]),
                      ),
                      if (q.explanation case final explanation?)
                        ListTile(subtitle: Text(explanation)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
