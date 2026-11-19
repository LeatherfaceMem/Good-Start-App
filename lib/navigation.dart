import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'branding.dart';
import 'reminders.dart';
import 'session_view.dart';
import 'study.dart';
import 'visuals.dart';

class StudyNavigation extends StatefulWidget {
  const StudyNavigation({
    super.key,
    required this.study,
    required this.tabRequest,
  });
  final Study study;
  final ValueNotifier<(int, int)> tabRequest;
  @override
  State<StudyNavigation> createState() => _StudyNavigationState();
}

class _StudyNavigationState extends State<StudyNavigation> {
  int tab = 0;
  bool topics = false;
  bool busy = false;
  final preparing = ValueNotifier<String?>(null);
  Study get study => widget.study;
  Words get t => Words(study);

  @override
  void initState() {
    super.initState();
    widget.tabRequest.addListener(followLink);
    if (widget.tabRequest.value.$1 != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) followLink();
      });
    }
  }

  @override
  void dispose() {
    widget.tabRequest.removeListener(followLink);
    preparing.dispose();
    super.dispose();
  }

  void followLink() {
    switch (widget.tabRequest.value.$1) {
      case 0:
        openTab(0);
      case 1:
        openTests();
      case 2:
        openExam();
      case 3:
        openProgress();
      case 4:
        openTab(2);
      case 5:
        openTests(byTopic: true);
    }
  }

  void openTab(int index) => setState(() => tab = index);

  void openTests({bool byTopic = false}) => setState(() {
    topics = byTopic;
    tab = 1;
  });

  void push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void openExam() => push(
    ListenableBuilder(
      listenable: Listenable.merge([study, preparing]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(examTitle)),
        body: exams(),
      ),
    ),
  );

  void openProgress() => push(
    Scaffold(
      appBar: AppBar(title: Text(progressTitle)),
      body: ProgressPage(study: study),
    ),
  );

  Future<void> openSession(
    String name,
    List<Question> questions, {
    bool exam = false,
  }) async {
    if (busy || questions.isEmpty) return;
    busy = true;
    try {
      final active = study.active;
      if (active != null) {
        if (active.label == name &&
            active.exam == exam &&
            (exam ||
                active.questions.first.identity == questions.first.identity)) {
          resume();
          return;
        }
        final replace = await confirm(
          context,
          t(
            'Փոխարինե՞լ ընթացիկ փորձը։',
            'Заменить текущую попытку?',
            'Replace the current attempt?',
          ),
          t('Սկսել նորը', 'Начать заново', 'Start new'),
        );
        if (!replace || !mounted) return;
      }
      preparing.value = name;
      final session = await study.begin(name, questions, exam: exam);
      if (mounted) push(SessionView(study: study, session: session));
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Չհաջողվեց բացել թեստը։',
                'Не удалось открыть тест.',
                'Could not open the test.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) preparing.value = null;
      busy = false;
    }
  }

  void resume() {
    final active = study.active;
    if (active != null) push(SessionView(study: study, session: active));
  }

  String get loading => t('Բեռնվում է…', 'Загрузка…', 'Loading…');
  String get examTitle =>
      t('Փորձնական քննություն', 'Пробный экзамен', 'Mock exam');
  String get mistakesTitle =>
      t('Կրկնել սխալները', 'Повторить ошибки', 'Review mistakes');
  String get savedTitle =>
      t('Պահպանված հարցեր', 'Сохранённые вопросы', 'Saved questions');
  String get progressTitle =>
      t('Իմ առաջադիմությունը', 'Мой прогресс', 'My progress');

  void library(bool mistakes) => push(
    QuestionLibrary(
      study: study,
      mistakes: mistakes,
      title: mistakes ? mistakesTitle : savedTitle,
      start: openSession,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final labels = [
      t('Գլխավոր', 'Главная', 'Home'),
      t('Թեստեր', 'Тесты', 'Tests'),
      t('Ավելին', 'Ещё', 'More'),
    ];
    final pages = [
      home(),
      Catalog(
        study: study,
        start: openSession,
        topics: topics,
        preparing: preparing,
        onMode: (value) => setState(() => topics = value),
        onExam: openExam,
      ),
      more(),
    ];
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && tab != 0) openTab(0);
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          title: const BrandMark(),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: IndexedStack(
            index: tab,
            children: [
              for (final (index, page) in pages.indexed)
                TickerMode(enabled: index == tab, child: page),
            ],
          ),
        ),
        bottomNavigationBar: GoodStartBottomNavigation(
          index: tab,
          labels: labels,
          onSelected: openTab,
        ),
      ),
    );
  }

  Widget home() {
    final theme = Theme.of(context);
    return StudyPage(
      storageKey: 'home',
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 15, bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Բարի գալուստ', 'Добро пожаловать', 'Welcome'),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                t(
                  'Պատրա՞ստ ես վարորդական քննությանը',
                  'Готовишься к экзамену по вождению?',
                  'Ready for your driving test?',
                ),
                style: theme.textTheme.headlineLarge,
              ),
            ],
          ),
        ),
        GoodStartPrimaryButton(
          key: const Key('open-practice'),
          label: t('Սկսել թեստը', 'Начать тест', 'Start a test'),
          onPressed: () => openTests(),
        ),
        GoodStartSecondaryButton(
          key: const Key('open-exam'),
          label: examTitle,
          icon: Icons.timer_outlined,
          onTap: openExam,
        ),
        GoodStartSecondaryButton(
          key: const Key('open-topics'),
          label: t('Սովորել ըստ թեմաների', 'Учить по темам', 'Study by topic'),
          icon: Icons.layers_outlined,
          onTap: () => openTests(byTopic: true),
        ),
        if (study.active != null)
          GoodStartSecondaryButton(
            label: t('Շարունակել', 'Продолжить', 'Resume'),
            icon: Icons.history_rounded,
            onTap: resume,
          ),
      ],
    );
  }

  Widget exams() {
    final available = study.examQuestions();
    final attempts = study.history.where((s) => s.exam).toList().reversed;
    final rules = study.rules;
    return StudyPage(
      storageKey: 'exam',
      children: [
        Section(
          examTitle,
          subtitle: t(
            'Վարժվիր ժամանակի սահմանափակմամբ։',
            'Тренируйся с ограничением по времени.',
            'Practice against the clock.',
          ),
        ),
        const SizedBox(height: 1),
        GroupPicker(study: study),
        RoadCard(
          child: Padding(
            padding: const EdgeInsets.all(21),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.timer_outlined, color: brandOrange, size: 33),
                const SizedBox(height: 10),
                Text(
                  study.demo
                      ? t.demo
                      : t(
                          'Հայաստանի տեսական քննություն',
                          'Теоретический экзамен Армении',
                          'Armenian theory exam',
                        ),
                  style: const TextStyle(
                    fontSize: 23,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  study.demo
                      ? t(
                          '4 հարց • 2 րոպե • անցողիկ՝ 3',
                          '4 вопроса • 2 минуты • проходной балл 3',
                          '4 questions • 2 minutes • pass at 3',
                        )
                      : t(
                          '${rules.screening} հոգեբանական հարց • ${rules.count} տեսական հարց • ${rules.seconds ~/ 60} րոպե • անցողիկ՝ ${rules.pass}',
                          '${rules.screening} психологических • ${rules.count} теоретических • ${rules.seconds ~/ 60} минут • проходной балл ${rules.pass}',
                          '${rules.screening} screening • ${rules.count} knowledge • ${rules.seconds ~/ 60} minutes • pass at ${rules.pass}',
                        ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('start-exam'),
                  style: FilledButton.styleFrom(
                    backgroundColor: brandOrange,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: preparing.value != null
                      ? null
                      : study.active?.exam == true
                      ? resume
                      : available.isEmpty || busy
                      ? null
                      : () => openSession(examTitle, available, exam: true),
                  child: preparing.value == examTitle
                      ? GoodStartLoading(label: loading, compact: true)
                      : Text(
                          study.active?.exam == true
                              ? t('Շարունակել', 'Продолжить', 'Resume')
                              : t(
                                  'Սկսել քննությունը',
                                  'Начать экзамен',
                                  'Start exam',
                                ),
                        ),
                ),
              ],
            ),
          ),
        ),
        if (available.isEmpty)
          GoodStartEmptyState(
            message: t(
              'Քննության համար անհրաժեշտ է ամբողջական հաստատված հարցաշար։',
              'Для экзамена требуется полный проверенный банк.',
              'The mock exam needs a complete verified question bank.',
            ),
            actionLabel: t(
              'Պաշտոնական հարցաշար',
              'Официальный банк вопросов',
              'Official question bank',
            ),
            onTap: () => openExternal(context, t, Uri.parse(study.source)),
          ),
        Section(
          t('Քննությունների պատմություն', 'История экзаменов', 'Exam history'),
        ),
        if (attempts.isEmpty)
          Text(
            t(
              'Ավարտված քննություններ դեռ չկան։',
              'Завершённых экзаменов пока нет.',
              'No completed exams yet.',
            ),
          ),
        for (final s in attempts)
          StudyTile(
            icon: s.passed ? Icons.check_circle_outline : Icons.history,
            title: s.label,
            subtitle: '${s.correct} / ${s.questions.length - s.screening}',
            onTap: () => push(ResultPage(study: study, session: s)),
          ),
      ],
    );
  }

  Widget more() => StudyPage(
    storageKey: 'more',
    children: [
      Section(t('Ավելին', 'Ещё', 'More')),
      StudyTile(
        icon: Icons.insights_outlined,
        title: progressTitle,
        onTap: openProgress,
      ),
      StudyTile(
        icon: Icons.history_edu_outlined,
        title: mistakesTitle,
        onTap: () => library(true),
      ),
      StudyTile(
        icon: Icons.bookmark_border_rounded,
        title: savedTitle,
        onTap: () => library(false),
      ),
      StudyTile(
        icon: Icons.directions_car_outlined,
        title: t(
          'Good Start ավտոդպրոց',
          'Автошкола Good Start',
          'Good Start Driving School',
        ),
        onTap: () => push(SchoolPage(study: study)),
      ),
      StudyTile(
        icon: Icons.settings_outlined,
        title: t('Կարգավորումներ', 'Настройки', 'Settings'),
        onTap: () => push(SettingsPage(study: study)),
      ),
    ],
  );
}

typedef StartPractice = Future<void> Function(
  String name,
  List<Question> questions,
);

class GroupPicker extends StatelessWidget {
  const GroupPicker({super.key, required this.study});
  final Study study;
  @override
  Widget build(BuildContext context) {
    final t = Words(study);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: study.group,
            items: [
              for (final group in study.rules.groups.entries)
                DropdownMenuItem(
                  value: group.key,
                  child: Text((group.value as List).join(' / ')),
                ),
            ],
            onChanged: (value) {
              if (value != null) study.setting('group', value);
            },
            hint: Text(t('Կարգ', 'Категория', 'Category')),
          ),
        ),
      ),
    );
  }
}

class Catalog extends StatefulWidget {
  const Catalog({
    super.key,
    required this.study,
    required this.start,
    required this.topics,
    required this.onMode,
    required this.preparing,
    required this.onExam,
  });
  final Study study;
  final StartPractice start;
  final bool topics;
  final ValueChanged<bool> onMode;
  final ValueListenable<String?> preparing;
  final VoidCallback onExam;
  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  String search = '';
  int filter = 0;
  bool get topics => widget.topics;

  @override
  void didUpdateWidget(Catalog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topics != topics) search = '';
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.preparing,
    builder: (context, pending, _) => buildCatalog(context, pending),
  );

  Widget buildCatalog(BuildContext context, String? pending) {
    final study = widget.study;
    final t = Words(study);
    final groups = <String, List<Question>>{};
    final catalog = study.catalog;
    final primer = catalog.any((q) => q.instructional);
    for (final q in catalog) {
      for (final group in topics ? [q.topic] : q.sets) {
        (groups[group] ??= []).add(q);
      }
    }
    final keys = groups.keys.toList()
      ..sort(
        (a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0) == 0
            ? a.compareTo(b)
            : (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0),
      );
    final states = [
      t('Բոլորը', 'Все', 'All'),
      t('Նոր', 'Новые', 'New'),
      t('Ընթացիկ', 'В процессе', 'In progress'),
      t('Ավարտված', 'Завершённые', 'Completed'),
    ];
    final contents = <Widget>[];
    for (final key in keys) {
      final questions = groups[key]!;
      final title = topics ? key : t('Թեստ $key', 'Тест $key', 'Test $key');
      final ids = questions.map((q) => q.identity).toSet();
      final visited = study.responses
          .where((a) => ids.contains(a.question.identity))
          .map((a) => a.question.identity)
          .toSet();
      final active = study.active;
      if (active != null) {
        visited.addAll(
          active.answers.keys
              .map((i) => active.questions[i].identity)
              .where(ids.contains),
        );
      }
      final last = study.history.reversed
          .where(
            (s) =>
                s.label == title &&
                !s.exam &&
                s.questions.first.language == study.language,
          )
          .firstOrNull;
      final status = last != null || visited.length == questions.length
          ? 3
          : visited.isNotEmpty || active?.label == title
          ? 2
          : 1;
      if (!title.toLowerCase().contains(search) ||
          !topics && groups.length > 6 && filter != 0 && filter != status) {
        continue;
      }
      contents.add(
        GoodStartTestCard(
          icon: topics
              ? Icons.layers_outlined
              : status == 3
              ? Icons.task_alt
              : Icons.assignment_outlined,
          title: title,
          status: states[status],
          progress: status == 2 ? visited.length / questions.length : null,
          loadingLabel: pending == title
              ? t('Բեռնվում է…', 'Загрузка…', 'Loading…')
              : null,
          onTap: pending == null ? () => widget.start(title, questions) : null,
        ),
      );
    }
    return StudyPage(
      storageKey: topics ? 'topics' : 'catalog',
      children: [
        Section(
          topics
              ? t('Սովորել ըստ թեմաների', 'Учить по темам', 'Study by topic')
              : t('Ընտրիր թեստը', 'Выбери тест', 'Choose a test'),
        ),
        Text(
          t('Վարորդական իրավունքի կարգը', 'Категория прав', 'Licence category'),
        ),
        GroupPicker(study: study),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(
              value: false,
              label: Text(t('Թեստեր', 'Тесты', 'Tests')),
            ),
            ButtonSegment(
              value: true,
              label: Text(t('Թեմաներ', 'Темы', 'Topics')),
            ),
          ],
          selected: {topics},
          onSelectionChanged: (values) => widget.onMode(values.single),
        ),
        if (groups.length > 6)
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey(topics),
                  onChanged: (value) =>
                      setState(() => search = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: t('Որոնել', 'Поиск', 'Search'),
                  ),
                ),
              ),
              if (!topics)
                PopupMenuButton<int>(
                  icon: const Icon(Icons.filter_list_rounded),
                  tooltip: t(
                    'Ըստ կարգավիճակի',
                    'По статусу',
                    'Filter by status',
                  ),
                  onSelected: (value) => setState(() => filter = value),
                  itemBuilder: (context) => [
                    for (final (index, state) in states.indexed)
                      CheckedPopupMenuItem(
                        value: index,
                        checked: filter == index,
                        child: Text(state),
                      ),
                  ],
                ),
            ],
          ),
        if (study.demo)
          Text(t.demo, style: Theme.of(context).textTheme.bodySmall),
        if (primer)
          Text(
            study.language == 'hy'
                ? t.primer
                : '${t.primer} ${t('Հարցերը հայերեն են։', 'Вопросы на армянском.', 'Questions are in Armenian.')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (contents.isEmpty)
          GoodStartEmptyState(
            icon: groups.isEmpty
                ? Icons.inventory_2_outlined
                : Icons.search_off_rounded,
            message: groups.isEmpty
                ? t.empty
                : t('Արդյունք չկա', 'Ничего не найдено', 'No matches'),
            actionLabel: catalog.isEmpty && !study.demo
                ? t(
                    'Պաշտոնական հարցաշար',
                    'Официальный банк вопросов',
                    'Official question bank',
                  )
                : null,
            onTap: () => openExternal(context, t, Uri.parse(study.source)),
          ),
        ...contents,
        if (!topics)
          GoodStartSecondaryButton(
            label: t('Փորձնական քննություն', 'Пробный экзамен', 'Mock exam'),
            icon: Icons.timer_outlined,
            onTap: widget.onExam,
          ),
      ],
    );
  }
}

class QuestionLibrary extends StatefulWidget {
  const QuestionLibrary({
    super.key,
    required this.study,
    required this.mistakes,
    required this.title,
    required this.start,
  });
  final Study study;
  final bool mistakes;
  final String title;
  final StartPractice start;
  @override
  State<QuestionLibrary> createState() => _QuestionLibraryState();
}

class _QuestionLibraryState extends State<QuestionLibrary> {
  String? topic;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.study,
    builder: (context, _) {
      final study = widget.study;
      final t = Words(study);
      final list = widget.mistakes
          ? study.mistakes
          : study.libraryQuestions
                .where((q) => study.bookmarks.contains(q.identity))
                .toList();
      final topics = list.map((q) => q.topic).toSet();
      final selected = topics.contains(topic) ? topic : null;
      final filtered = selected == null
          ? list
          : list.where((q) => q.topic == selected).toList();
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: StudyPage(
          children: [
            if (widget.mistakes)
              Text(
                t(
                  'Հարցը կհեռացվի այստեղից երկու ճիշտ պատասխանից հետո։',
                  'Вопрос исчезнет после двух верных ответов.',
                  'A question clears after two correct answers.',
                ),
              ),
            if (topics.isNotEmpty)
              Wrap(
                spacing: 7,
                children: [
                  for (final value in topics)
                    FilterChip(
                      label: Text(value),
                      selected: selected == value,
                      onSelected: (on) =>
                          setState(() => topic = on ? value : null),
                    ),
                ],
              ),
            if (filtered.isEmpty)
              StudyTile(
                icon: Icons.inbox_outlined,
                title: t(
                  'Այս ցանկը դատարկ է։',
                  'Список пока пуст.',
                  'This list is empty.',
                ),
              ),
            if (filtered.isNotEmpty)
              FilledButton(
                onPressed: () => widget.start(widget.title, filtered),
                child: Text(t('Վարժվել', 'Тренироваться', 'Practice')),
              ),
            for (final q in filtered)
              StudyTile(
                icon: Icons.help_outline,
                title: q.prompt,
                subtitle: q.topic,
                onTap: () => widget.start(widget.title, [q]),
              ),
          ],
        ),
      );
    },
  );
}

class Metric extends StatelessWidget {
  const Metric(this.value, this.label, {super.key});
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: Theme.of(context).textTheme.titleLarge),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class ProgressPage extends StatelessWidget {
  const ProgressPage({super.key, required this.study});
  final Study study;
  @override
  Widget build(BuildContext context) {
    final t = Words(study);
    final answers = study.responses.toList();
    final correct = answers.where((a) => a.correct).length;
    final minutes =
        study.history.fold(
          0,
          (sum, session) => sum + session.elapsed.inSeconds,
        ) ~/
        60;
    final now = DateTime.now();
    final week = List.generate(7, (i) {
      final day = DateTime(now.year, now.month, now.day - 6 + i);
      final count = answers
          .where((a) => DateUtils.isSameDay(a.session.finished?.toLocal(), day))
          .length;
      return (day, count);
    });
    final max = week.fold(1, (high, item) => item.$2 > high ? item.$2 : high);
    final topics = <String, List<bool>>{};
    for (final a in answers.where(
      (entry) => entry.question.language == study.language,
    )) {
      (topics[a.question.topic] ??= []).add(a.correct);
    }
    final accuracy = topics.map(
      (k, v) => MapEntry(k, v.where((a) => a).length / v.length),
    );
    final ranked = accuracy.keys.toList()
      ..sort((a, b) => accuracy[b]!.compareTo(accuracy[a]!));
    final locale = MaterialLocalizations.of(context);
    return StudyPage(
      storageKey: 'progress',
      children: [
        Section(
          t('Ուսման առաջընթացը', 'Прогресс обучения', 'Learning progress'),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Wrap(
              spacing: 25,
              runSpacing: 14,
              children: [
                Metric(
                  '${answers.length}',
                  t('Պատասխան', 'Ответов', 'Answers'),
                ),
                Metric(
                  answers.isEmpty
                      ? '—'
                      : '${(correct * 100 / answers.length).round()}%',
                  t('Ճշտություն', 'Точность', 'Accuracy'),
                ),
                Metric(
                  '${study.history.where((s) => !s.exam).length}',
                  t('Ավարտված թեստ', 'Тестов', 'Tests completed'),
                ),
                Metric(
                  '${study.history.where((s) => s.passed).length}',
                  t('Հանձնած քննություն', 'Экзаменов сдано', 'Exams passed'),
                ),
                Metric('$minutes', t('Րոպե', 'Минут', 'Minutes studied')),
                Metric(
                  '${study.streak}',
                  t('Օր անընդմեջ', 'Дней подряд', 'Day streak'),
                ),
              ],
            ),
          ),
        ),
        Section(t('Վերջին 7 օրը', 'Последние 7 дней', 'Last 7 days')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (day, count) in week)
                  Expanded(
                    child: Semantics(
                      label: '${locale.formatShortDate(day)}: $count',
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          Text('$count'),
                          const SizedBox(height: 5),
                          AnimatedContainer(
                            duration: motion(context),
                            width: 15,
                            height: 5 + 72 * count / max,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('${day.day}'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (ranked.isNotEmpty) ...[
          Section(
            t(
              'Արդյունքներն ըստ թեմայի',
              'Результаты по темам',
              'Topic performance',
            ),
          ),
          for (final key in ranked)
            StudyTile(
              icon: Icons.insights,
              title: key,
              subtitle:
                  '${(accuracy[key]! * 100).round()}% • ${topics[key]!.length}',
            ),
        ],
      ],
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.study});
  final Study study;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: study,
    builder: (context, _) {
      final t = Words(study);
      return Scaffold(
        appBar: AppBar(
          title: Text(t('Կարգավորումներ', 'Настройки', 'Settings')),
        ),
        body: StudyPage(
          children: [
            Section(t('Լեզու', 'Язык', 'Language')),
            Wrap(
              spacing: 8,
              children: [
                for (final item in const {
                  'hy': 'Հայերեն',
                  'ru': 'Русский',
                  'en': 'English',
                }.entries)
                  ChoiceChip(
                    label: Text(item.value),
                    selected: study.language == item.key,
                    onSelected: (_) => study.setting('language', item.key),
                  ),
              ],
            ),
            Section(t('Տեսք', 'Оформление', 'Appearance')),
            Wrap(
              spacing: 8,
              children: [
                for (final item in {
                  'system': t('Համակարգային', 'Системное', 'System'),
                  'light': t('Բաց', 'Светлое', 'Light'),
                  'dark': t('Մուգ', 'Тёмное', 'Dark'),
                }.entries)
                  ChoiceChip(
                    key: Key('theme-${item.key}'),
                    label: Text(item.value),
                    selected: (study.settings['theme'] ?? 'system') == item.key,
                    onSelected: (_) => study.setting('theme', item.key),
                  ),
              ],
            ),
            Card(
              child: SwitchListTile(
                title: Text(t('Թրթռում', 'Виброотклик', 'Haptic feedback')),
                value: study.haptics,
                onChanged: (value) => study.setting('haptics', value),
              ),
            ),
            ReminderSettings(study: study),
            StudyTile(
              icon: Icons.download_done_outlined,
              title: t(
                'Անցանց բովանդակություն',
                'Офлайн-материалы',
                'Offline content',
              ),
              subtitle:
                  '${study.version} • ${study.questions.length}\n${study.source}',
              onTap: () => openExternal(context, t, Uri.parse(study.source)),
            ),
            StudyTile(
              icon: Icons.lock_outline,
              title: t('Գաղտնիություն', 'Конфиденциальность', 'Privacy'),
              onTap: () => study.school['privacyUrl'] is String
                  ? openExternal(
                      context,
                      t,
                      Uri.parse(study.school['privacyUrl']),
                    )
                  : showAbout(
                      context,
                      t('Գաղտնիություն', 'Конфиденциальность', 'Privacy'),
                      t(
                        'Ուսման տվյալները պահվում են այս սարքում։ Հաշիվ անհրաժեշտ չէ։',
                        'Данные обучения хранятся на этом устройстве. Учётная запись не нужна.',
                        'Learning data is stored on this device. No account is required.',
                      ),
                    ),
            ),
            StudyTile(
              icon: Icons.info_outline,
              title: t('Հավելվածի մասին', 'О приложении', 'About the app'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'Good Start',
                applicationVersion: '1.1.0',
              ),
            ),
            StudyTile(
              icon: Icons.delete_outline,
              title: t(
                'Ջնջել ուսման տվյալները',
                'Сбросить прогресс',
                'Reset learning progress',
              ),
              onTap: () async {
                if (await confirm(
                  context,
                  t(
                    'Ջնջե՞լ պատմությունը, ընթացիկ փորձը և էջանիշները։',
                    'Удалить историю, текущую попытку и закладки?',
                    'Delete history, the active attempt and bookmarks?',
                  ),
                  t('Ջնջել', 'Удалить', 'Delete'),
                )) {
                  await study.reset();
                }
              },
            ),
          ],
        ),
      );
    },
  );
}

class SchoolPage extends StatelessWidget {
  const SchoolPage({super.key, required this.study});
  final Study study;
  @override
  Widget build(BuildContext context) {
    final t = Words(study);
    final school = study.school;
    String? localized(Object? value) {
      if (value is Map) {
        return (value[study.language] ?? value['hy']) as String?;
      }
      return value as String?;
    }

    final programs = (school['courses'] as List? ?? []).cast<Json>();
    final phone = school['phone'] as String?;
    final email = school['email'] as String?;
    final address = localized(school['address']);
    final map = school['mapUrl'] as String?;
    final social = (school['social'] as List? ?? []).cast<Json>();
    Widget contact(IconData icon, String title, Uri? url) => StudyTile(
      icon: icon,
      title: title,
      onTap: url == null ? null : () => openExternal(context, t, url),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Good Start')),
      body: StudyPage(
        children: [
          Card(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: ColoredBox(
                color: Colors.black,
                child: const SizedBox(
                  height: 215,
                  child: GoodStartLogo(width: 215),
                ),
              ),
            ),
          ),
          Section(
            t(
              'Good Start ավտոդպրոց',
              'Автошкола Good Start',
              'Good Start Driving School',
            ),
            subtitle: localized(school['about']),
          ),
          if (programs.isEmpty)
            StudyTile(
              icon: Icons.school_outlined,
              title: t('Դասընթացներ', 'Курсы', 'Courses'),
              subtitle: t(
                'Դասընթացների տվյալները դեռ հասանելի չեն։',
                'Информация о курсах пока недоступна.',
                'Course details are currently unavailable.',
              ),
            ),
          for (final course in programs)
            StudyTile(
              icon: Icons.school_outlined,
              title:
                  localized(course['title']) ?? t('Դասընթաց', 'Курс', 'Course'),
              subtitle: localized(course['description']),
            ),
          if (phone == null &&
              email == null &&
              address == null &&
              social.isEmpty)
            StudyTile(
              icon: Icons.contact_mail_outlined,
              title: t('Կապ', 'Контакты', 'Contact'),
              subtitle: t(
                'Կոնտակտային տվյալները դեռ հասանելի չեն։',
                'Контактные данные пока недоступны.',
                'Contact details are currently unavailable.',
              ),
            ),
          if (phone != null)
            contact(
              Icons.call_outlined,
              phone,
              Uri(scheme: 'tel', path: phone),
            ),
          if (email != null)
            contact(
              Icons.mail_outline,
              email,
              Uri(scheme: 'mailto', path: email),
            ),
          if (address != null)
            contact(
              Icons.location_on_outlined,
              address,
              map == null ? null : Uri.parse(map),
            ),
          for (final link in social)
            contact(
              Icons.open_in_new,
              localized(link['title']) ?? link['url'],
              Uri.parse(link['url']),
            ),
        ],
      ),
    );
  }
}

Future<void> openExternal(BuildContext context, Words t, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on Exception {
    // Use the same message when the platform declines or rejects the link.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          t(
            'Չհաջողվեց բացել հղումը։',
            'Не удалось открыть ссылку.',
            'Could not open the link.',
          ),
        ),
      ),
    );
  }
}

Future<bool> confirm(BuildContext context, String title, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<void> showAbout(BuildContext context, String title, String text) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
        ],
      ),
    );
