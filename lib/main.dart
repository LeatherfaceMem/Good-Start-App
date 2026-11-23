import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lottie/lottie.dart';

import 'branding.dart';
import 'study.dart';
import 'navigation.dart';
import 'visuals.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      ['Loading 49 | Car Types'],
      await rootBundle.loadString('assets/animations/LICENSE-LottieFiles.txt'),
    );
  });
  if (!WidgetsBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .disableAnimations) {
    try {
      await AssetLottie(carAsset).load();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
  }
  runApp(const GoodStart());
}

class GoodStart extends StatefulWidget {
  const GoodStart({super.key, this.study});
  final Study? study;

  @override
  State<GoodStart> createState() => _GoodStartState();
}

class _GoodStartState extends State<GoodStart> with WidgetsBindingObserver {
  final navigator = GlobalKey<NavigatorState>();
  final tabRequest = ValueNotifier<(int, int)>((0, 0));
  late final light = goodStartTheme(Brightness.light);
  late final dark = goodStartTheme(Brightness.dark);
  bool introComplete = false;
  late Future<Study> load = widget.study == null
      ? SqliteStore.load()
      : Future.value(widget.study);

  int? tabFrom(Uri uri) {
    if (uri.hasScheme && (uri.scheme != 'goodstart' || uri.host != 'app')) {
      return null;
    }
    return const {
      '/': 0,
      '/tests': 1,
      '/exam': 2,
      '/progress': 3,
      '/more': 4,
      '/topics': 5,
    }[uri.path];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initial = Uri.tryParse(
      WidgetsBinding.instance.platformDispatcher.defaultRouteName,
    );
    if (initial != null) tabRequest.value = (tabFrom(initial) ?? 0, 0);
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final tab = tabFrom(routeInformation.uri);
    if (tab == null) return false;
    navigator.currentState?.popUntil((route) => route.isFirst);
    tabRequest.value = (tab, tabRequest.value.$2 + 1);
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tabRequest.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Study>(
    future: load,
    builder: (context, snapshot) {
      final study = snapshot.data;
      return ListenableBuilder(
        listenable: study ?? tabRequest,
        builder: (context, _) => MaterialApp(
          title: 'Good Start',
          navigatorKey: navigator,
          initialRoute: '/',
          debugShowCheckedModeBanner: false,
          locale: Locale(study?.language ?? 'hy'),
          supportedLocales: const [Locale('hy'), Locale('ru'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: light,
          darkTheme: dark,
          themeMode: ThemeMode.values.byName(
            study?.settings['theme'] ?? 'system',
          ),
          home: study != null
              ? StartGate(study: study, tabRequest: tabRequest)
              : Scaffold(
                  body: Center(
                    child: snapshot.hasError
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('Չհաջողվեց բացել տեղային տվյալները։'),
                              TextButton(
                                onPressed: () =>
                                    setState(() => load = SqliteStore.load()),
                                child: const Text('Կրկին փորձել'),
                              ),
                            ],
                          )
                        : introComplete
                        ? const GoodStartLoading(label: 'Բեռնվում է…')
                        : null,
                  ),
                ),
          builder: (context, child) => Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                excluding: !introComplete,
                child: child ?? const SizedBox.shrink(),
              ),
              if (!introComplete)
                GoodStartSplashScreen(
                  onComplete: () => setState(() => introComplete = true),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class StartGate extends StatefulWidget {
  const StartGate({super.key, required this.study, required this.tabRequest});
  final Study study;
  final ValueNotifier<(int, int)> tabRequest;
  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  int page = 0;
  final controller = PageController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final study = widget.study;
    final t = Words(study);
    if (study.onboarded) {
      return StudyNavigation(study: study, tabRequest: widget.tabRequest);
    }
    final slides = [
      (
        Icons.alt_route_rounded,
        t(
          'Սովորիր վարելու կանոնները',
          'Изучи правила движения',
          'Learn the rules of the road',
        ),
        t(
          'Սկսիր ճանապարհային երթևեկության հիմնական կանոններից։',
          'Начни с основных правил дорожного движения.',
          'Start with the fundamentals of safe driving.',
        ),
      ),
      (
        Icons.fact_check_outlined,
        t('Փորձիր քեզ թեստերում', 'Проверь себя', 'Put your knowledge to work'),
        t(
          'Վարժվիր ըստ թեմաների և վերադարձիր դժվար հարցերին։',
          'Решай задания по темам и возвращайся к сложным вопросам.',
          'Practice by topic and revisit difficult questions.',
        ),
      ),
      (
        Icons.flag_outlined,
        t(
          'Պատրաստվիր քննությանը',
          'Подготовься к экзамену',
          'Get ready for your exam',
        ),
        t(
          'Հետևիր առաջընթացիդ և վարժվիր ժամանակաչափով։',
          'Следи за прогрессом и тренируйся с таймером.',
          'Track your progress and practice with a timer.',
        ),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        minimum: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const BrandMark(),
                const Spacer(),
                TextButton(
                  onPressed: () => study.setting('onboarded', true),
                  child: Text(t('Բաց թողնել', 'Пропустить', 'Skip')),
                ),
              ],
            ),
            Expanded(
              child: PageView.builder(
                controller: controller,
                onPageChanged: (value) => setState(() => page = value),
                itemCount: slides.length,
                itemBuilder: (context, index) {
                  final (icon, title, description) = slides[index];
                  return Center(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RoadCard(
                            child: SizedBox(
                              height: 180,
                              child: Center(
                                child: Icon(icon, size: 80, color: brandOrange),
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            title,
                            style: Theme.of(context).textTheme.headlineLarge,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            description,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < slides.length; i++)
                  AnimatedContainer(
                    duration: motion(context),
                    height: 6,
                    width: i == page ? 25 : 7,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: i == page
                          ? brandOrange
                          : Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('onboarding-next'),
              onPressed: () {
                if (page == slides.length - 1) {
                  study.setting('onboarded', true);
                } else if (MediaQuery.disableAnimationsOf(context)) {
                  controller.jumpToPage(page + 1);
                } else {
                  controller.nextPage(
                    duration: motion(context),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              child: Text(
                page == slides.length - 1
                    ? t('Սկսել', 'Начать', 'Get started')
                    : t('Հաջորդը', 'Далее', 'Continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
