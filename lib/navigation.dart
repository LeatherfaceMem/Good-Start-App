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
    bool customExam = false,
    bool restartExam = false,
  }) async {
    if (busy || !customExam && questions.isEmpty) return;
    busy = true;
    try {
      final active = study.active;
      if (active != null) {
        if (!restartExam &&
            active.label == name &&
            active.exam == exam &&
            (exam ||
                active.questions.first.identity == questions.first.identity)) {
          if (exam) {
            resume();
            return;
          }
          final choice = await resumePracticeDialog(context, t);
          if (!mounted || choice == null) return;
          if (choice == PracticeChoice.resume) {
            resume();
            return;
          }
        } else {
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
      }
      preparing.value = name;
      final session = customExam
          ? await study.beginMockExam(name)
          : await study.begin(name, questions, exam: exam);
      if (mounted && session != null) {
        push(SessionView(study: study, session: session));
      }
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

  Future<void> openPractice(PracticeTest test) async {
    if (busy) return;
    busy = true;
    try {
      final draft = study.practiceDraft(test.id);
      if (draft != null) {
        final choice = await resumePracticeDialog(context, t);
        if (!mounted || choice == null) return;
        if (choice == PracticeChoice.resume) {
          push(SessionView(study: study, session: draft));
          return;
        }
      }
      preparing.value = test.id;
      final session = await study.beginPractice(
        test,
        practiceTitle(t, test.number),
        replace: draft,
      );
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
  String get examTitle => practiceExamTitle(t);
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
        startPractice: openPractice,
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
    final available = study.demo ? study.examQuestions() : <Question>[];
    final ready = study.demo ? available.isNotEmpty : study.mockExam.ready;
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
                          'Good Start-ի փորձնական ձևաչափ',
                          'Учебный формат Good Start',
                          'Good Start practice format',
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
                          'Քննությունը բաղկացած է 23 հարցից՝ 3 հոգեբանական, 19 տեսական և 1 առաջին օգնության հարց։',
                          'Всего 23 вопроса — 3 психологических, 19 теоретических и 1 по первой помощи.',
                          '23 questions — 3 psychological, 19 driving theory, and 1 first aid.',
                        ),
                ),
                if (!study.demo) ...[
                  const SizedBox(height: 8),
                  Text(
                    t(
                      '${rules.seconds ~/ 60} րոպե։ Անցնելու համար անհրաժեշտ է ճիշտ պատասխանել բոլոր 3 հոգեբանական և գիտելիքների առնվազն 18 հարցի 20-ից։',
                      '${rules.seconds ~/ 60} минут. Нужны верные ответы на все 3 психологических вопроса и минимум 18 из 20 вопросов на знание.',
                      '${rules.seconds ~/ 60} minutes. Pass all 3 psychological questions and at least 18 of 20 knowledge questions.',
                    ),
                  ),
                  Text(
                    t(
                      'Կիրառվում է ընդհանուր հայերեն A/B/C հարցաշարը։',
                      'Используется общий банк вопросов A/B/C.',
                      'All listed categories use the shared A/B/C question bank.',
                    ),
                  ),
                ],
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
                      : !ready || busy
                      ? null
                      : () => openSession(
                          examTitle,
                          available,
                          exam: true,
                          customExam: !study.demo,
                        ),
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
                if (ready && study.active?.exam == true)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => openSession(
                            examTitle,
                            available,
                            exam: true,
                            customExam: !study.demo,
                            restartExam: true,
                          ),
                    child: Text(
                      t(
                        'Սկսել նոր քննություն',
                        'Начать новый экзамен',
                        'Start a new exam',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!ready && !study.demo)
          GoodStartEmptyState(
            key: const Key('mock-exam-unavailable'),
            message: [
              if (study.mockExam.psychological.length <
                  MockExamPool.screeningCount)
                t(
                  'Քննության համար անհրաժեշտ է 3 հաստատված հոգեբանական հարց։ Հասանելի է՝ ${study.mockExam.psychological.length}։',
                  'Нужны 3 проверенных психологических вопроса. Доступно: ${study.mockExam.psychological.length}.',
                  'The exam needs 3 approved psychological questions. Available: ${study.mockExam.psychological.length}.',
                ),
              if (!study.mockExam.hasEnoughTheory)
                t(
                  'Քննության համար անհրաժեշտ է առնվազն 19 հաստատված տեսական հարց։',
                  'Нужно не менее 19 проверенных вопросов по теории.',
                  'The exam needs at least 19 verified driving theory questions.',
                ),
              if (study.mockExam.firstAid.isEmpty)
                t(
                  'Հաստատված առաջին օգնության հարցեր հասանելի չեն։',
                  'Проверенные вопросы по первой помощи недоступны.',
                  'Verified first-aid questions are unavailable.',
                ),
            ].join('\n'),
            actionLabel: t(
              'Բացել վարժանքները',
              'Открыть тренировку',
              'Open practice tests',
            ),
            onTap: () {
              Navigator.of(context).pop();
              openTests();
            },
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
            key: const Key('license-category'),
            value: study.licenseCategory,
            items: [
              for (final category in Study.licenseCategories)
                DropdownMenuItem(value: category, child: Text(category)),
            ],
            onChanged: (value) {
              if (value != null) study.setting('licenseCategory', value);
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
    required this.startPractice,
    required this.topics,
    required this.onMode,
    required this.preparing,
    required this.onExam,
  });
  final Study study;
  final StartPractice start;
  final ValueChanged<PracticeTest> startPractice;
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
    if (topics) return buildTopics(study, t, pending);
    if (study.practiceTests.isNotEmpty) {
      return buildNumberedCatalog(study, t, pending);
    }
    final groups = <(bool, String), List<Question>>{};
    final review = !topics && study.reviewQuestions.isNotEmpty;
    final catalog = review ? study.reviewQuestions : study.catalog;
    final primer = catalog.any((q) => q.instructional);
    for (final q in catalog) {
      final number = q.officialGroup;
      if (!topics && number != null) {
        (groups[(true, '$number')] ??= []).add(q);
      } else {
        for (final group in topics ? [q.topic] : q.sets) {
          (groups[(false, group)] ??= []).add(q);
        }
      }
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a.$1 != b.$1) return a.$1 ? -1 : 1;
        final numberOrder = (int.tryParse(a.$2) ?? 0).compareTo(
          int.tryParse(b.$2) ?? 0,
        );
        return numberOrder == 0 ? a.$2.compareTo(b.$2) : numberOrder;
      });
    final states = [
      t('Բոլորը', 'Все', 'All'),
      t('Նոր', 'Новые', 'New'),
      t('Ընթացիկ', 'В процессе', 'In progress'),
      t('Ավարտված', 'Завершённые', 'Completed'),
    ];
    final contents = <Widget>[];
    final responses = study.responses.map((a) => a.question.identity).toSet();
    final active = study.active;
    if (active != null) {
      responses.addAll(
        active.answers.keys.map((i) => active.questions[i].identity),
      );
    }
    for (final (official, label) in keys) {
      final questions = groups[(official, label)]!;
      if (official) {
        questions.sort(
          (a, b) => (a.officialNumber ?? 0).compareTo(b.officialNumber ?? 0),
        );
      }
      final title = topics
          ? label
          : official
          ? t('Խումբ $label', 'Группа $label', 'Group $label')
          : t('Թեստ $label', 'Тест $label', 'Test $label');
      final ids = questions.map((q) => q.identity).toSet();
      final visited = ids.where(responses.contains).length;
      final status = visited == questions.length
          ? 3
          : visited > 0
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
          status: t(
            '${questions.length} հարց',
            '${questions.length} вопросов',
            '${questions.length} questions',
          ),
          progress: visited > 0 ? visited / questions.length : null,
          actionLabel: official ? t('Սկսել', 'Начать', 'Start') : null,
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
              : t('Վարորդական թեստեր', 'Водительские тесты', 'Driving tests'),
        ),
        if (!review) ...[
          Text(
            t(
              'Վարորդական իրավունքի կարգը',
              'Категория прав',
              'Licence category',
            ),
          ),
          GroupPicker(study: study),
        ],
        modePicker(t),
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
            label: practiceExamTitle(t),
            icon: Icons.timer_outlined,
            onTap: widget.onExam,
          ),
      ],
    );
  }

  Widget buildTopics(Study study, Words t, String? pending) {
    Widget topic({
      required String id,
      required String title,
      required String description,
      required String unavailable,
      required IconData icon,
      required List<Question> questions,
    }) => GoodStartTestCard(
      key: Key(id),
      title: title,
      icon: icon,
      status: questions.isEmpty
          ? '$description\n$unavailable'
          : '$description\n${t('${questions.length} հարց', '${questions.length} вопросов', '${questions.length} questions')}',
      loadingLabel: pending == title
          ? t('Բեռնվում է…', 'Загрузка…', 'Loading…')
          : null,
      onTap: pending != null
          ? null
          : () {
              if (questions.isEmpty) {
                showAbout(context, title, unavailable);
              } else {
                widget.start(title, questions);
              }
            },
    );
    return StudyPage(
      storageKey: 'topics',
      children: [
        Section(t('Թեմաներ', 'Темы', 'Topics')),
        modePicker(t),
        topic(
          id: 'psychological-topic',
          title: t(
            'Հոգեբանական հարցեր',
            'Психологические вопросы',
            'Psychological Questions',
          ),
          description: t(
            'Գունային պատկերների ուսումնական վարժություններ։ Բժշկական ախտորոշման համար չեն։',
            'Учебные упражнения с цветными изображениями. Не предназначены для медицинской диагностики.',
            'Educational practice with color images. Not for medical diagnosis.',
          ),
          unavailable: t(
            'Հաստատված հարցեր և նկարների օգտագործման թույլտվություն դեռ հասանելի չեն։',
            'Проверенные вопросы и разрешение на использование изображений пока недоступны.',
            'Verified questions and permission to bundle the images are still needed.',
          ),
          icon: Icons.visibility_outlined,
          questions: study.mockExam.psychological,
        ),
        topic(
          id: 'first-aid-topic',
          title: t(
            'Առաջին օգնության հարցեր',
            'Вопросы по первой помощи',
            'First Aid Questions',
          ),
          description: t(
            'Վարժվիր առաջին օգնության հարցերով',
            'Тренируйтесь отвечать на вопросы по первой помощи',
            'Practice first-aid questions',
          ),
          unavailable: t(
            'Այս տարբերակում հարցեր հասանելի չեն։',
            'В этой версии вопросы недоступны.',
            'First-aid questions are unavailable in this build.',
          ),
          icon: Icons.medical_services_outlined,
          questions: study.mockExam.firstAid,
        ),
      ],
    );
  }

  Widget buildNumberedCatalog(Study study, Words t, String? pending) {
    final tests = study.practiceTests;
    final currentIds = tests.map((test) => test.id).toSet();
    final olderDrafts = [
      for (final draft in study.practiceDrafts)
        if (!currentIds.contains(draft.testId))
          PracticeTest(draft.version, draft.testNumber!, draft.questions),
    ];
    final latest = {for (final result in study.history) ?result.testId: result};
    final visible = tests.where(
      (test) => practiceTitle(t, test.number).toLowerCase().contains(search),
    );
    Widget row(PracticeTest test, {bool archived = false}) {
      final draft = study.practiceDraft(test.id);
      final result = latest[test.id];
      final count = test.questions.length;
      final progress = draft != null
          ? draft.answers.length / count
          : result != null
          ? result.correct / count
          : 0.0;
      final detail = draft != null
          ? t(
              'Պատասխանված՝ ${draft.answers.length}/$count',
              'Отвечено: ${draft.answers.length}/$count',
              'Answered ${draft.answers.length}/$count',
            )
          : result != null
          ? t(
              'Արդյունք՝ ${result.correct}/$count',
              'Результат: ${result.correct}/$count',
              'Score ${result.correct}/$count',
            )
          : t('Չսկսված', 'Не начат', 'Not started');
      return GoodStartPracticeCard(
        key: ValueKey('practice-${test.id}'),
        title: practiceTitle(t, test.number),
        subtitle:
            'A, B, C • ${t('$count հարց', '$count вопросов', '$count questions')}',
        detail: archived ? '$detail • ${test.version}' : detail,
        progress: progress,
        completed: draft == null && result != null,
        started: draft != null || result != null,
        loadingLabel: pending == test.id
            ? t('Բեռնվում է…', 'Загрузка…', 'Loading…')
            : null,
        onTap: pending == null ? () => widget.startPractice(test) : null,
      );
    }

    return StudyPage(
      storageKey: 'catalog',
      children: [
        Section(t('Թեստեր', 'Тесты', 'Tests')),
        GroupPicker(study: study),
        modePicker(t),
        TextField(
          onChanged: (value) =>
              setState(() => search = value.trim().toLowerCase()),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: t('Որոնել թեստը', 'Найти тест', 'Find a test'),
          ),
        ),
        for (final test in visible) row(test),
        if (visible.isEmpty)
          GoodStartEmptyState(
            icon: Icons.search_off_rounded,
            message: t('Արդյունք չկա', 'Ничего не найдено', 'No matches'),
          ),
        if (olderDrafts.isNotEmpty && search.isEmpty) ...[
          Section(
            t(
              'Նախորդ տարբերակի թեստեր',
              'Тесты прошлой версии',
              'Tests from previous versions',
            ),
          ),
          for (final test in olderDrafts) row(test, archived: true),
        ],
      ],
    );
  }

  Widget modePicker(Words t) => SegmentedButton<bool>(
    segments: [
      ButtonSegment(value: false, label: Text(t('Թեստեր', 'Тесты', 'Tests'))),
      ButtonSegment(value: true, label: Text(t('Թեմաներ', 'Темы', 'Topics'))),
    ],
    selected: {topics},
    onSelectionChanged: (values) => widget.onMode(values.single),
  );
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
            for (final canonical in filtered)
              if (study.displayQuestion(canonical) case final displayed)
                StudyTile(
                  icon: Icons.help_outline,
                  title: displayed.prompt,
                  subtitle: displayed.language == 'hy' && study.language != 'hy'
                      ? t.armenianQuestion
                      : displayed.topic,
                  onTap: () => widget.start(widget.title, [canonical]),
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
            Card(
              child: SwitchListTile(
                key: const Key('sound-effects'),
                title: Text(
                  t('Ձայնային էֆեկտներ', 'Звуковые эффекты', 'Sound Effects'),
                ),
                subtitle: Text(
                  t(
                    'Վարժության պատասխանների համար',
                    'Для ответов в тренировке',
                    'For practice answers',
                  ),
                ),
                value: study.soundEffects,
                onChanged: (value) => study.setting('soundEffects', value),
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
              subtitle: study.practiceTests.isEmpty
                  ? t.primer
                  : t(
                      '${study.reviewQuestions.length} տեսական և ${study.psychologicalQuestions.length} հոգեբանական հարց',
                      '${study.reviewQuestions.length} вопросов по теории и ${study.psychologicalQuestions.length} психологических упражнений',
                      '${study.reviewQuestions.length} theory questions and ${study.psychologicalQuestions.length} psychological exercises',
                    ),
              onTap: () => openExternal(context, t, Uri.parse(study.source)),
            ),
            StudyTile(
              icon: Icons.lock_outline,
              title: privacyTitle(t),
              onTap: () => showPrivacy(context, t),
            ),
            if (legalPageUrl(study, 'supportUrl') case final support?)
              StudyTile(
                icon: Icons.help_outline,
                title: t('Աջակցություն', 'Поддержка', 'Support'),
                onTap: () => openExternal(context, t, support),
              ),
            StudyTile(
              icon: Icons.info_outline,
              title: t('Հավելվածի մասին', 'О приложении', 'About the app'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'Good Start',
                applicationVersion: '1.2.0',
                applicationLegalese: t(
                  'Վարորդական տեսության ուսուցման անկախ հավելված։ Այն չի ներկայացնում Հայաստանի Հանրապետության պետական մարմինները և չունի նրանց հավանությունը։',
                  'Независимое приложение для изучения теории вождения. Оно не представляет государственные органы Армении и не заявляет об их одобрении.',
                  'Independent driving-theory education. Good Start does not represent or claim endorsement by an Armenian government agency.',
                ),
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

Uri? legalPageUrl(Study study, String field) {
  final configured = study.school[field];
  if (configured is! String) return null;
  final url = Uri.tryParse(configured);
  if (url == null || url.scheme != 'https' || url.host.isEmpty) return null;
  final lang = study.language;
  if (lang != 'ru' && lang != 'en') return url;
  final segments = url.pathSegments.where((part) => part.isNotEmpty).toList();
  if (segments.isEmpty) return url;
  segments.insert(segments.length - 1, lang);
  return url.replace(pathSegments: [...segments, '']);
}

String privacyTitle(Words t) => t(
  'Գաղտնիության քաղաքականություն',
  'Политика конфиденциальности',
  'Privacy Policy',
);

Future<void> showPrivacy(BuildContext context, Words t) {
  final online = legalPageUrl(t.study, 'privacyUrl');
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(privacyTitle(t)),
      content: Text(
        t(
          'Good Start — Ավտոդպրոց։ Այս քաղաքականությունն ուժի մեջ է 2026 թ. նոյեմբերի 24-ից։ Ծրագրի հրապարակային հաշիվը GitHub-ում LeatherfaceMem-ն է։ Հաշիվ անհրաժեշտ չէ։\n\n'
              'Պատասխանները, ընթացիկ փորձերը, արդյունքները, էջանիշները և կարգավորումները պահվում են սարքում։ Ըստ ցանկության հիշեցումները օգտագործում են սարքի ժամային գոտին և համակարգային ծանուցումները։\n\n'
              'Հավելվածը ուսման տվյալները չի ուղարկում մշակողին և չի օգտագործում գովազդի, վերլուծության կամ խափանումների հաշվետվության ծառայություններ։ Արտաքին հղումները բացվում են դիտարկիչում։ Կայքն ու աջակցության հարթակը սպասարկում է GitHub-ը՝ իր կանոններով։\n\n'
              'Կարգավորումներից կարող եք ջնջել փորձերը, պատմությունը և էջանիշները՝ պահպանելով կարգավորումները։ Համակարգային պահուստավորումը կախված է սարքի կարգավորումներից։ Հավելվածը տարիք կամ ծննդյան ամսաթիվ չի պահանջում։\n\n'
              'Գաղտնիության հարցերի համար գրեք goodstartcontact@gmail.com հասցեին։ Անձնական տեղեկություններ մի հրապարակեք։ Թարմացումները հրապարակվում են առցանց։',
          'Good Start — Автошкола. Политика действует с 24 ноября 2026 года. Публичный аккаунт проекта на GitHub — LeatherfaceMem. Учётная запись не требуется.\n\n'
              'Ответы, текущие попытки, результаты, закладки и настройки хранятся на устройстве. Для необязательных напоминаний используются часовой пояс устройства и системные уведомления.\n\n'
              'Приложение не передаёт учебные данные разработчику и не использует сервисы рекламы, аналитики или отчётности о сбоях. Внешние ссылки открываются в браузере. Сайт и канал поддержки работают на GitHub по его правилам.\n\n'
              'В настройках можно удалить попытки, историю и закладки, сохранив настройки. Резервное копирование зависит от настроек устройства. Приложение не запрашивает возраст или дату рождения.\n\n'
              'По вопросам конфиденциальности пишите на goodstartcontact@gmail.com. Не публикуйте личные сведения. Обновления публикуются на сайте.',
          'Good Start — Driving School. Effective November 24, 2026. The public project account on GitHub is LeatherfaceMem. You can use the app without an account.\n\n'
              'Answers, attempts, results, bookmarks, and settings are stored on your device. Optional reminders use your device time zone and system notifications.\n\n'
              'The app does not send learning data to the developer or use advertising, analytics, or crash-reporting services. External links open in your browser. GitHub hosts the site and support channel under its own privacy terms.\n\n'
              'Use Settings → Reset learning progress to remove attempts, history, and bookmarks while keeping your settings. System backups depend on device settings. The app does not request your age or birth date.\n\n'
              'For privacy questions, email goodstartcontact@gmail.com. Keep personal information out of public posts. Policy updates are published online.',
        ),
      ),
      actions: [
        if (online != null)
          TextButton(
            onPressed: () => openExternal(context, t, online),
            child: Text(t('Բացել առցանց', 'Открыть на сайте', 'Open online')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    ),
  );
}

String practiceExamTitle(Words t) => t(
  'Վարորդական տեսական քննություն',
  'Теоретический экзамен по вождению',
  'Driving theory exam',
);

String practiceTitle(Words t, int number) =>
    t('Թեստ $number', 'Тест $number', 'Test $number');

enum PracticeChoice { resume, restart }

Future<PracticeChoice?> resumePracticeDialog(BuildContext context, Words t) =>
    showDialog<PracticeChoice>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          t('Կիսատ թողած թեստ', 'Незавершённый тест', 'Unfinished test'),
        ),
        content: Text(
          t(
            'Դուք այս թեստը դեռ չեք ավարտել։ Ցանկանո՞ւմ եք շարունակել այնտեղից, որտեղ կանգ եք առել, թե՞ սկսել նորից։\n\nՆորից սկսելու դեպքում այս կիսատ փորձի պատասխանները կջնջվեն։',
            'Продолжить с того места, где вы остановились, или начать заново?\n\nПри перезапуске ответы текущей попытки будут сброшены.',
            'Resume where you left off or start over?\n\nStarting over clears the answers from this unfinished attempt.',
          ),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  key: const Key('practice-resume'),
                  onPressed: () =>
                      Navigator.pop(context, PracticeChoice.resume),
                  child: Text(t('Շարունակել', 'Продолжить', 'Resume')),
                ),
                const SizedBox(height: 6),
                OutlinedButton(
                  key: const Key('practice-restart'),
                  onPressed: () =>
                      Navigator.pop(context, PracticeChoice.restart),
                  child: Text(t('Սկսել նորից', 'Начать заново', 'Start over')),
                ),
                TextButton(
                  key: const Key('practice-cancel'),
                  onPressed: () => Navigator.pop(context),
                  child: Text(t('Չեղարկել', 'Отмена', 'Cancel')),
                ),
              ],
            ),
          ),
        ],
      ),
    );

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
