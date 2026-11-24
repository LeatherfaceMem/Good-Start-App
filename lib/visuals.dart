import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'branding.dart';
import 'study.dart';

const brandOrange = Color(0xFFF38C30);
const brandInk = Color(0xFF151515);

class Words {
  const Words(this.study);
  final Study study;
  String call(String hy, String ru, String en) => switch (study.language) {
    'ru' => ru,
    'en' => en,
    _ => hy,
  };
  String get empty => call(
    'Ստուգված հարցերը դեռ հասանելի չեն։',
    'Проверенные вопросы пока недоступны.',
    'Verified questions are currently unavailable.',
  );
  String get demo => call(
    'Մշակման օրինակներ • պաշտոնական հարցաշար չեն',
    'Данные для разработки • не официальный банк',
    'Development fixtures • unofficial',
  );
  String get primer => call(
    'Good Start-ի վարժություններ՝ հիմնված ՀՀ երթևեկության կանոնների վրա։',
    'Упражнения Good Start на основе правил дорожного движения Армении.',
    'Good Start exercises based on Armenia’s road rules.',
  );
  String get armenianQuestion => call(
    'Հարցը հասանելի է հայերեն։',
    'Вопрос доступен на армянском.',
    'This question is available in Armenian.',
  );
}

Duration motion(BuildContext context) => MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 260);

ThemeData goodStartTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: brandOrange,
    brightness: brightness,
    surface: dark ? brandInk : Colors.white,
    primary: dark ? brandOrange : const Color(0xFF954000),
  );
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamilyFallback: const ['Noto Sans Armenian'],
  );
  return base.copyWith(
    scaffoldBackgroundColor: dark
        ? const Color(0xFF080808)
        : const Color(0xFFF8F9FA),
    textTheme: base.textTheme.copyWith(
      headlineLarge: base.textTheme.headlineLarge?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.18,
        fontSize: 31,
      ),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        height: 1.22,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.42),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .48)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        backgroundColor: brandOrange,
        foregroundColor: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.asset(
          iconAsset,
          width: 39,
          height: 39,
          cacheWidth: 112,
          excludeFromSemantics: true,
        ),
      ),
      const SizedBox(width: 10),
      Text('Good Start', style: Theme.of(context).textTheme.titleMedium),
    ],
  );
}

class GoodStartLogo extends StatelessWidget {
  const GoodStartLogo({super.key, required this.width});
  final double width;

  @override
  Widget build(BuildContext context) => Image.asset(
    logoAsset,
    width: width,
    semanticLabel: 'Good Start',
    errorBuilder: (_, _, _) => SvgPicture.asset(
      'assets/brand/good_start_logo_traced.svg',
      width: width,
      semanticsLabel: 'Good Start',
    ),
  );
}

class RoadCard extends StatelessWidget {
  const RoadCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: brandInk,
      borderRadius: BorderRadius.circular(22),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: Colors.white),
      child: child,
    ),
  );
}

class GoodStartPrimaryButton extends StatelessWidget {
  const GoodStartPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: GoodStartPress(
      enabled: onPressed != null,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 64),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        icon: const Icon(Icons.play_arrow_rounded, size: 27),
        label: Text(label, textAlign: TextAlign.center),
      ),
    ),
  );
}

class GoodStartPress extends StatefulWidget {
  const GoodStartPress({super.key, required this.enabled, required this.child});
  final bool enabled;
  final Widget child;

  @override
  State<GoodStartPress> createState() => _GoodStartPressState();
}

class _GoodStartPressState extends State<GoodStartPress> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return Listener(
      onPointerDown: widget.enabled
          ? (_) => setState(() => pressed = true)
          : null,
      onPointerUp: (_) => setState(() => pressed = false),
      onPointerCancel: (_) => setState(() => pressed = false),
      child: AnimatedScale(
        scale: pressed && widget.enabled ? .984 : 1,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class GoodStartSecondaryButton extends StatelessWidget {
  const GoodStartSecondaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GoodStartPress(
    enabled: true,
    child: StudyTile(icon: icon, title: label, onTap: onTap),
  );
}

class GoodStartProgressIndicator extends StatelessWidget {
  const GoodStartProgressIndicator({
    super.key,
    required this.value,
    this.height = 5,
  });
  final double value;
  final double height;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0, 1)),
    duration: motion(context),
    curve: Curves.easeOutCubic,
    builder: (context, progress, _) => LinearProgressIndicator(
      value: progress,
      minHeight: height,
      borderRadius: BorderRadius.circular(height),
    ),
  );
}

class GoodStartTestCard extends StatelessWidget {
  const GoodStartTestCard({
    super.key,
    required this.title,
    required this.icon,
    required this.status,
    required this.onTap,
    this.progress,
    this.loadingLabel,
    this.actionLabel,
  });
  final String title, status;
  final IconData icon;
  final VoidCallback? onTap;
  final double? progress;
  final String? loadingLabel;
  final String? actionLabel;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      contentPadding: const EdgeInsets.symmetric(vertical: 7, horizontal: 16),
      onTap: onTap,
      leading: CircleAvatar(child: Icon(icon, size: 22)),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(status),
          if (progress case final value?) ...[
            const SizedBox(height: 6),
            GoodStartProgressIndicator(value: value),
          ],
        ],
      ),
      trailing: loadingLabel == null
          ? actionLabel == null
                ? const Icon(Icons.chevron_right_rounded)
                : Text(
                    actionLabel!,
                    style: Theme.of(context).textTheme.labelLarge,
                  )
          : GoodStartLoading(label: loadingLabel!, compact: true),
    ),
  );
}

class GoodStartPracticeCard extends StatelessWidget {
  const GoodStartPracticeCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.detail,
    required this.progress,
    required this.completed,
    required this.started,
    required this.onTap,
    this.loadingLabel,
  });

  final String title, subtitle, detail;
  final double progress;
  final bool completed, started;
  final VoidCallback? onTap;
  final String? loadingLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = started ? colors.primary : colors.onSurfaceVariant;
    return GoodStartPress(
      enabled: onTap != null,
      child: Card(
        child: ListTile(
          onTap: onTap,
          isThreeLine: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 8,
          ),
          leading: ExcludeSemantics(
            child: SizedBox.square(
              dimension: 50,
              child: Stack(
                fit: StackFit.expand,
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 4,
                    strokeCap: StrokeCap.round,
                    color: accent,
                    backgroundColor: colors.surfaceContainerHighest,
                  ),
                  Padding(
                    padding: const EdgeInsets.all(7),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${(progress * 100).round()}%',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          title: Text(title, style: theme.textTheme.titleMedium),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(subtitle),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(color: accent),
              ),
            ],
          ),
          trailing: loadingLabel == null
              ? Icon(
                  completed ? Icons.check_rounded : Icons.chevron_right_rounded,
                  color: accent,
                )
              : GoodStartLoading(label: loadingLabel!, compact: true),
        ),
      ),
    );
  }
}

class GoodStartQuestionCard extends StatelessWidget {
  const GoodStartQuestionCard({
    super.key,
    required this.prompt,
    this.diagram,
    this.answers = const [],
  });
  final String prompt;
  final Widget? diagram;
  final List<Widget> answers;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            prompt,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(height: 1.36),
          ),
          if (diagram case final image?) ...[const SizedBox(height: 12), image],
          for (final answer in answers) ...[const SizedBox(height: 10), answer],
        ],
      ),
    ),
  );
}

class GoodStartEmptyState extends StatelessWidget {
  const GoodStartEmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inventory_2_outlined,
    this.actionLabel,
    this.onTap,
  });
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(23),
      child: Column(
        children: [
          Icon(icon, size: 31, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 9),
          Text(message, textAlign: TextAlign.center),
          if (actionLabel case final label?)
            TextButton(onPressed: onTap, child: Text(label)),
        ],
      ),
    ),
  );
}

class GoodStartBottomNavigation extends StatelessWidget {
  const GoodStartBottomNavigation({
    super.key,
    required this.index,
    required this.labels,
    required this.onSelected,
  });
  final int index;
  final List<String> labels;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => NavigationBar(
    animationDuration: motion(context),
    selectedIndex: index,
    onDestinationSelected: onSelected,
    destinations: [
      NavigationDestination(
        key: const Key('tab-0'),
        icon: const Icon(Icons.home_outlined),
        selectedIcon: const Icon(Icons.home_rounded),
        label: labels[0],
      ),
      NavigationDestination(
        key: const Key('tab-1'),
        icon: const Icon(Icons.assignment_outlined),
        selectedIcon: const Icon(Icons.assignment_rounded),
        label: labels[1],
      ),
      NavigationDestination(
        key: const Key('tab-2'),
        icon: const Icon(Icons.more_horiz_rounded),
        label: labels[2],
      ),
    ],
  );
}

class Section extends StatelessWidget {
  const Section(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        if (subtitle != null) ...[const SizedBox(height: 6), Text(subtitle!)],
      ],
    ),
  );
}

class StudyTile extends StatelessWidget {
  const StudyTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: CircleAvatar(child: Icon(icon, size: 21)),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing:
          trailing ??
          (onTap == null ? null : const Icon(Icons.chevron_right_rounded)),
      onTap: onTap,
    ),
  );
}

class StudyPage extends StatelessWidget {
  const StudyPage({super.key, required this.children, this.storageKey});
  final List<Widget> children;
  final String? storageKey;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 690),
      child: ListView(
        key: storageKey == null ? null : PageStorageKey(storageKey),
        padding: EdgeInsets.fromLTRB(
          19,
          10,
          19,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
        ],
      ),
    ),
  );
}
