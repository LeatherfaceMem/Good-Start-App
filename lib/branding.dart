import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

const logoAsset = 'assets/brand/good_start_logo_transparent.png';
const iconAsset = 'assets/brand/good_start_app_icon_1024.png';
const carAsset = 'assets/animations/good_start_car_loading.json';
const _brandRevealDuration = Duration(milliseconds: 2400);
Interval _revealBetween(int start, int end) => Interval(
  start / _brandRevealDuration.inMilliseconds,
  end / _brandRevealDuration.inMilliseconds,
  curve: Curves.easeOutCubic,
);
const _layers = [
  'assets/brand/good_start_shield_layer.png',
  'assets/brand/good_start_good_layer.png',
  'assets/brand/good_start_start_layer.png',
];

class GoodStartLoading extends StatelessWidget {
  const GoodStartLoading({
    super.key,
    required this.label,
    this.compact = false,
  });

  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final size = compact ? 54.0 : 92.0;
    return Semantics(
      label: label,
      liveRegion: true,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: size,
            child: reduced
                ? const Icon(Icons.directions_car_filled_outlined)
                : Lottie.asset(
                    carAsset,
                    repeat: true,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.directions_car_filled_outlined),
                  ),
          ),
          if (!compact) Text(label, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class GoodStartSplashScreen extends StatefulWidget {
  const GoodStartSplashScreen({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<GoodStartSplashScreen> createState() => _GoodStartSplashScreenState();
}

class _GoodStartSplashScreenState extends State<GoodStartSplashScreen>
    with TickerProviderStateMixin {
  late final car = AnimationController(vsync: this)
    ..addStatusListener(_carStatus);
  late final reveal = AnimationController(
    vsync: this,
    duration: _brandRevealDuration,
  )..addStatusListener(_logoStatus);
  bool started = false;
  bool showingLogo = false;
  bool completed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _complete());
    } else if (!started) {
      for (final asset in _layers) {
        precacheImage(AssetImage(asset), context);
      }
    }
  }

  void _play(LottieComposition composition) {
    if (!mounted || started || showingLogo || completed) return;
    started = true;
    car.duration = composition.duration * .9;
    car.forward();
  }

  void _carStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _showLogo();
  }

  void _showLogo() {
    if (!mounted || showingLogo || completed) return;
    setState(() => showingLogo = true);
    reveal.forward();
  }

  void _logoStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _complete();
  }

  void _complete() {
    if (!mounted || completed) return;
    completed = true;
    widget.onComplete();
  }

  @override
  void dispose() {
    car.dispose();
    reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: AbsorbPointer(
        child: AnimatedBuilder(
          animation: reveal,
          builder: (_, child) => Opacity(
            opacity: 1 - _revealBetween(2050, 2400).transform(reveal.value),
            child: child,
          ),
          child: ColoredBox(
            color: Colors.black,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final width = (bounds.biggest.shortestSide * .87).clamp(
                    0.0,
                    340.0,
                  );
                  return Center(
                    child: reduced
                        ? Image.asset(
                            logoAsset,
                            width: width,
                            semanticLabel: 'Good Start',
                          )
                        : Stack(
                            alignment: Alignment.center,
                            children: [
                              AnimatedBuilder(
                                animation: reveal,
                                builder: (context, child) => reveal.value >= .1
                                    ? const SizedBox.shrink()
                                    : Opacity(
                                        opacity:
                                            1 -
                                            _revealBetween(
                                              0,
                                              240,
                                            ).transform(reveal.value),
                                        child: child,
                                      ),
                                child: SizedBox.square(
                                  dimension: width,
                                  child: Lottie.asset(
                                    carAsset,
                                    controller: car,
                                    repeat: false,
                                    frameRate: FrameRate.composition,
                                    onLoaded: _play,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) {
                                      WidgetsBinding.instance
                                          .addPostFrameCallback(
                                            (_) => _showLogo(),
                                          );
                                      return const SizedBox.shrink();
                                    },
                                  ),
                                ),
                              ),
                              if (showingLogo)
                                GoodStartAnimatedLogo(
                                  animation: reveal,
                                  width: width,
                                ),
                            ],
                          ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GoodStartAnimatedLogo extends StatelessWidget {
  const GoodStartAnimatedLogo({
    super.key,
    required this.animation,
    required this.width,
  });

  final Animation<double> animation;
  final double width;

  @override
  Widget build(BuildContext context) {
    final intervals = [
      _revealBetween(0, 520),
      _revealBetween(520, 760),
      _revealBetween(760, 1080),
    ];
    return SizedBox.square(
      dimension: width,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Semantics(
            label: 'Good Start',
            image: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (final (index, layer) in _layers.indexed)
                  AnimatedBuilder(
                    animation: animation,
                    child: Image.asset(
                      layer,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                    builder: (_, child) {
                      final value = intervals[index].transform(animation.value);
                      return Opacity(
                        opacity: value,
                        child: index == 0
                            ? Transform.scale(
                                scale: .91 + .09 * value,
                                alignment: const Alignment(0, -.27),
                                child: child,
                              )
                            : Transform.translate(
                                offset: Offset(
                                  0,
                                  index == 2 ? (1 - value) * 9 : 0,
                                ),
                                child: child,
                              ),
                      );
                    },
                  ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: width * .83,
            child: AnimatedBuilder(
              animation: animation,
              builder: (_, child) {
                final value = _revealBetween(
                  1080,
                  1500,
                ).transform(animation.value);
                return Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, (1 - value) * 7),
                    child: child,
                  ),
                );
              },
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Ավտոդպրոց',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: 'Noto Sans Armenian',
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
