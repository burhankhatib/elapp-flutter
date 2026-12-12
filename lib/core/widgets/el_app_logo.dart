import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';

import '../theme/app_tokens.dart';

/// Exact 5-path SVG vector definitions (`viewBox 0 0 1920 1920`) ported from
/// `ahgpt2/components/el-app-logo.tsx`.
class ElLogoPaths {
  const ElLogoPaths._();

  static const double viewBoxSize = 1920.0;

  static const String bubbleSvg =
      'M926.179,603.662H291.503c-95.725.241-171.116,87.018-171.168,179.99l-.192,344.13c-.057,102.927,78.293,188.248,181.03,188.299l134.789.068c24.059,3.293,44.415,23.054,44.476,48.302l.434,179.853,235.515-215.277c11.227-10.262,25.931-12.932,41.216-12.936l482.101-.127c29.878-.008,57.28-9.835,82.313-24.567,60.43-35.564,92.95-101.333,91.367-170.917l-2.138-93.945c-4.828-67.029-19.801-131.97-48.57-192.539-11.577-24.374-25.463-46.796-46.183-63.66-69.455-56.53-176.272-76.86-265.001-91.137-16.367-2.634-27.59-16.002-27.595-31.074-.005-16.081,11.83-29.553,28.897-32.368,78.837-13.002,157.602-26.318,228.061-65.452,41.889-23.266,72.582-56.59,92.085-100.269,17.835-39.943,32.602-79.944,41.109-123.108l17.201-87.27c3.303-16.758,16.14-27.646,32.406-27.118,15.44.501,27.385,12.597,29.672,29.801,9.389,70.633,25.738,138.551,55.171,203.355,21.534,47.411,53.913,83.499,100.397,107.122,71.848,36.513,142.364,50.138,221.398,62.448,16.57,2.581,28.173,15.129,28.763,30.491.569,14.834-9.615,30.083-26.227,32.856-85.926,14.343-189.741,35.034-258.584,87.715-69.534,53.21-102.545,194.558-102.761,281.508l-.242,97.546c-.237,95.562-54.404,180.084-135.055,230.264-41.06,23.032-84.799,38.571-133.457,38.583l-475.347.116-294.634,273.073c-17.026,15.78-34.327,25.084-57.114,17.204-19.429-6.719-34.286-25.005-34.304-48.908l-.176-240.886-102.73-1.161c-138.947-10.505-250.969-125.404-255.99-266.521l-1.518-348.205c-.506-116.033,63.263-222.687,168.64-271.028,34.421-15.79,70.576-24.859,109.562-24.869h951.996l-324.941,100.616Z';

  static const String largeStarSvg =
      'M1461.668,899.535c10.392-37.923,21.964-71.161,39.367-104.365,43.278-85.624,110.602-120.143,198.564-147.297-31.054-9.593-58.47-20.604-86.445-34.664-84.109-43.997-126.068-112.106-151.306-204.362-10.071,32.184-20.92,62.027-36.288,91.462-44.885,84.15-111.652,119.51-198.704,147.867,34.589,11.822,65.177,22.763,94.845,39.559,81.54,45.175,117.069,125.318,139.968,211.8Z';

  static const String smallStarSvg =
      'M1760.953,476.356c-.889,3.602-5.595,8.767-8.475,8.828-3.756.08-8.427-4.883-9.389-8.93l-11.532-48.54c-10.799-45.456-57.782-56.994-99.976-64.974-4.089-.773-9.246-4.986-9.571-8.692-.292-3.337,4.564-9.169,7.853-9.988l50.323-12.53c23.908-5.953,42.742-24.868,49.055-48.322l14.363-53.364c.822-3.054,5.924-7.967,8.887-7.528s7.667,5.511,8.408,8.42l12.72,49.91c6.407,25.141,25.572,44.884,51.256,51.253l49.799,12.35c2.592.643,7.475,5.511,8.08,8.107.707,3.03-4.16,8.561-7.248,9.334l-48.371,12.118c-26.043,6.525-47.508,26.875-53.948,52.971l-12.234,49.575Z';

  static const String letterESvg =
      'M725.623,991.212h-149.32v94.136h176.371v73.037h-271.319v-393.86h271.861v73.308h-176.912v83.046h149.32v70.332Z';

  static const String letterLSvg =
      'M886.304,1085.349h165.28v73.037h-260.228v-393.86h94.948v320.823Z';

  static final ui.Path bubble = parseSvgPathData(bubbleSvg);
  static final ui.Path largeStar = parseSvgPathData(largeStarSvg);
  static final ui.Path smallStar = parseSvgPathData(smallStarSvg);
  static final ui.Path letterE = parseSvgPathData(letterESvg);
  static final ui.Path letterL = parseSvgPathData(letterLSvg);
}

/// Native GPU-accelerated port of EL App's animated 5-path hero mark (`ELAppMark`).
///
/// Choreographed sequence (2.46s active + optional 8s idle replay):
/// 1. 3D Y-axis card flip of speech bubble + "EL" around `(46.45%, 54.1%)`
/// 2. Synchronized large-star fade/scale and small-star pulse
/// 3. 1.5s gradient dash-offset light sweep traveling around the bubble contour
/// 4. Gradient small-star reveal + sweep fade-out
class ElAppAnimatedLogo extends StatefulWidget {
  const ElAppAnimatedLogo({
    super.key,
    this.size = 44,
    this.color,
    this.animate = true,
    this.autoRepeat = true,
    this.tapToReplay = true,
  });

  final double size;
  final Color? color;
  final bool animate;
  final bool autoRepeat;
  final bool tapToReplay;

  @override
  State<ElAppAnimatedLogo> createState() => ElAppAnimatedLogoState();
}

class ElAppAnimatedLogoState extends State<ElAppAnimatedLogo>
    with SingleTickerProviderStateMixin {
  static const Duration _sequenceDuration = Duration(milliseconds: 2460);
  static const Duration _replayDelay = Duration(seconds: 8);

  late final AnimationController _controller;
  Timer? _replayTimer;
  bool _hasPlayedInitial = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _sequenceDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            mounted &&
            widget.animate &&
            widget.autoRepeat) {
          _replayTimer?.cancel();
          _replayTimer = Timer(_replayDelay, () {
            if (mounted && !_controller.isAnimating) {
              play();
            }
          });
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!_hasPlayedInitial && widget.animate && !disableAnimations) {
      _hasPlayedInitial = true;
      play();
    }
  }

  void play() {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!widget.animate || disableAnimations || _controller.isAnimating) {
      return;
    }
    _replayTimer?.cancel();
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _replayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final markColor = widget.color ?? context.elColors.foreground;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    if (!widget.animate || disableAnimations) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _StaticLogoPainter(color: markColor),
        ),
      );
    }

    Widget content = SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final state = _LogoTimelineState.evaluate(_controller.value);

          // 3D card flip around (46.45%, 54.1%) with 360px equivalent perspective
          final pivotX = widget.size * 0.4645;
          final pivotY = widget.size * 0.5410;
          final flipMatrix = Matrix4.identity()
            ..translateByDouble(pivotX, pivotY, 0, 1)
            ..setEntry(3, 2, 0.0028)
            ..rotateY(state.bubbleRotateY)
            ..translateByDouble(-pivotX, -pivotY, 0, 1);

          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Transform(
                transform: flipMatrix,
                child: CustomPaint(
                  painter: _BubbleAndLettersPainter(color: markColor),
                ),
              ),
              CustomPaint(
                painter: _StarsAndSweepPainter(
                  color: markColor,
                  largeStarScale: state.largeStarScale,
                  largeStarOpacity: state.largeStarOpacity,
                  smallStarScale: state.smallStarScale,
                  smallStarGradientOpacity: state.smallStarGradientOpacity,
                  sweepProgress: state.sweepProgress,
                  sweepOpacity: state.sweepOpacity,
                ),
              ),
            ],
          );
        },
      ),
    );

    if (widget.tapToReplay) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: play,
        child: content,
      );
    }

    return Semantics(
      label: 'EL App Logo',
      image: true,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: content,
      ),
    );
  }
}

class _LogoTimelineState {
  const _LogoTimelineState({
    required this.bubbleRotateY,
    required this.largeStarScale,
    required this.largeStarOpacity,
    required this.smallStarScale,
    required this.smallStarGradientOpacity,
    required this.sweepProgress,
    required this.sweepOpacity,
  });

  final double bubbleRotateY;
  final double largeStarScale;
  final double largeStarOpacity;
  final double smallStarScale;
  final double smallStarGradientOpacity;
  final double sweepProgress;
  final double sweepOpacity;

  static _LogoTimelineState evaluate(double t) {
    // Resting state before first tick or at end
    if (t <= 0.0) {
      return const _LogoTimelineState(
        bubbleRotateY: 0,
        largeStarScale: 1,
        largeStarOpacity: 1,
        smallStarScale: 1,
        smallStarGradientOpacity: 0,
        sweepProgress: 0,
        sweepOpacity: 0,
      );
    }

    // Normalized segments across 2460ms total:
    // [0.00 .. 0.13] (320ms): Flip out
    // [0.13 .. 0.26] (320ms): Flip in from -90 deg
    // [0.26 .. 0.87] (1500ms): Gradient stroke sweep along bubble contour
    // [0.87 .. 1.00] (320ms): Gradient small-star spring reveal + sweep fade
    const tFlipOutEnd = 0.13;
    const tFlipInEnd = 0.26;
    const tSweepEnd = 0.87;

    if (t <= tFlipOutEnd) {
      final p = Curves.easeInOut.transform(t / tFlipOutEnd);
      return _LogoTimelineState(
        bubbleRotateY: (math.pi / 2) * p,
        largeStarScale: ui.lerpDouble(1.0, 0.55, p)!,
        largeStarOpacity: ui.lerpDouble(1.0, 0.0, p)!,
        smallStarScale: ui.lerpDouble(1.0, 1.45, p)!,
        smallStarGradientOpacity: 0,
        sweepProgress: 0,
        sweepOpacity: 0,
      );
    }

    if (t <= tFlipInEnd) {
      final p = Curves.easeInOut
          .transform((t - tFlipOutEnd) / (tFlipInEnd - tFlipOutEnd));
      return _LogoTimelineState(
        bubbleRotateY: ui.lerpDouble(-math.pi / 2, 0.0, p)!,
        largeStarScale: ui.lerpDouble(0.55, 1.0, p)!,
        largeStarOpacity: ui.lerpDouble(0.0, 1.0, p)!,
        smallStarScale: ui.lerpDouble(1.45, 1.0, p)!,
        smallStarGradientOpacity: 0,
        sweepProgress: 0,
        sweepOpacity: 0,
      );
    }

    if (t <= tSweepEnd) {
      final p =
          Curves.easeInOut.transform((t - tFlipInEnd) / (tSweepEnd - tFlipInEnd));
      return _LogoTimelineState(
        bubbleRotateY: 0,
        largeStarScale: 1,
        largeStarOpacity: 1,
        smallStarScale: 1,
        smallStarGradientOpacity: 0,
        sweepProgress: p,
        sweepOpacity: 1,
      );
    }

    final p = Curves.easeOut.transform((t - tSweepEnd) / (1.0 - tSweepEnd));
    return _LogoTimelineState(
      bubbleRotateY: 0,
      largeStarScale: 1,
      largeStarOpacity: 1,
      smallStarScale: 1,
      smallStarGradientOpacity: p,
      sweepProgress: 1.0,
      sweepOpacity: 1.0 - p,
    );
  }
}

class _StaticLogoPainter extends CustomPainter {
  const _StaticLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / ElLogoPaths.viewBoxSize;
    canvas.save();
    canvas.scale(scale, scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(ElLogoPaths.bubble, paint);
    canvas.drawPath(ElLogoPaths.largeStar, paint);
    canvas.drawPath(ElLogoPaths.smallStar, paint);
    canvas.drawPath(ElLogoPaths.letterE, paint);
    canvas.drawPath(ElLogoPaths.letterL, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StaticLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _BubbleAndLettersPainter extends CustomPainter {
  const _BubbleAndLettersPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / ElLogoPaths.viewBoxSize;
    canvas.save();
    canvas.scale(scale, scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(ElLogoPaths.bubble, paint);
    canvas.drawPath(ElLogoPaths.letterE, paint);
    canvas.drawPath(ElLogoPaths.letterL, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BubbleAndLettersPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _StarsAndSweepPainter extends CustomPainter {
  const _StarsAndSweepPainter({
    required this.color,
    required this.largeStarScale,
    required this.largeStarOpacity,
    required this.smallStarScale,
    required this.smallStarGradientOpacity,
    required this.sweepProgress,
    required this.sweepOpacity,
  });

  final Color color;
  final double largeStarScale;
  final double largeStarOpacity;
  final double smallStarScale;
  final double smallStarGradientOpacity;
  final double sweepProgress;
  final double sweepOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / ElLogoPaths.viewBoxSize;
    canvas.save();
    canvas.scale(scale, scale);

    // 1. Large star around (76.21%, 34.07%)
    if (largeStarOpacity > 0.001) {
      const lx = ElLogoPaths.viewBoxSize * 0.7621;
      const ly = ElLogoPaths.viewBoxSize * 0.3407;
      canvas.save();
      canvas.translate(lx, ly);
      canvas.scale(largeStarScale, largeStarScale);
      canvas.translate(-lx, -ly);
      final paint = Paint()
        ..color = color.withValues(alpha: largeStarOpacity.clamp(0.0, 1.0))
        ..style = PaintingStyle.fill;
      canvas.drawPath(ElLogoPaths.largeStar, paint);
      canvas.restore();
    }

    // 2. Solid small star around (91.05%, 18.42%)
    {
      const sx = ElLogoPaths.viewBoxSize * 0.9105;
      const sy = ElLogoPaths.viewBoxSize * 0.1842;
      canvas.save();
      canvas.translate(sx, sy);
      canvas.scale(smallStarScale, smallStarScale);
      canvas.translate(-sx, -sy);
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      canvas.drawPath(ElLogoPaths.smallStar, paint);
      canvas.restore();
    }

    // 3. Gradient small star overlay
    if (smallStarGradientOpacity > 0.001) {
      final bounds = ElLogoPaths.smallStar.getBounds();
      final opacity = smallStarGradientOpacity.clamp(0.0, 1.0);
      final gradPaint = Paint()
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.linear(
          bounds.topLeft,
          bounds.bottomRight,
          [
            const Color(0xFFDDD6FE).withValues(alpha: opacity),
            const Color(0xFF7C3AED).withValues(alpha: opacity),
            const Color(0xFF22D3EE).withValues(alpha: opacity),
          ],
          const [0.0, 0.42, 1.0],
        );
      canvas.drawPath(ElLogoPaths.smallStar, gradPaint);
    }

    // 4. Bubble outline sweep (`strokeDasharray="0.18 0.82"`)
    if (sweepOpacity > 0.001) {
      final metrics = ElLogoPaths.bubble.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final metric = metrics.first;
        final totalLen = metric.length;
        const segmentRatio = 0.18;
        final segLen = totalLen * segmentRatio;
        final start = (sweepProgress.clamp(0.0, 1.0) * totalLen) % totalLen;
        final end = start + segLen;

        final sweepPath = ui.Path();
        if (end <= totalLen) {
          sweepPath.addPath(metric.extractPath(start, end), Offset.zero);
        } else {
          sweepPath.addPath(metric.extractPath(start, totalLen), Offset.zero);
          sweepPath.addPath(
            metric.extractPath(0, end - totalLen),
            Offset.zero,
          );
        }

        final op = sweepOpacity.clamp(0.0, 1.0);
        final sweepPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 46.0
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(
            const Offset(120, 420),
            const Offset(1700, 1500),
            [
              const Color(0xFFC4B5FD).withValues(alpha: 0.15 * op),
              const Color(0xFF8B5CF6).withValues(alpha: op),
              const Color(0xFF22D3EE).withValues(alpha: op),
              const Color(0xFFDDD6FE).withValues(alpha: 0.20 * op),
            ],
            const [0.0, 0.42, 0.72, 1.0],
          );
        canvas.drawPath(sweepPath, sweepPaint);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StarsAndSweepPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.largeStarScale != largeStarScale ||
        oldDelegate.largeStarOpacity != largeStarOpacity ||
        oldDelegate.smallStarScale != smallStarScale ||
        oldDelegate.smallStarGradientOpacity != smallStarGradientOpacity ||
        oldDelegate.sweepProgress != sweepProgress ||
        oldDelegate.sweepOpacity != sweepOpacity;
  }
}

/// Branded header lockup matching `ELAppHeaderLockup` ("EL APP" / "ال أپ").
class ElAppHeaderLockup extends StatelessWidget {
  const ElAppHeaderLockup({
    super.key,
    required this.isArabic,
    this.logoSize = 36,
    this.hideWordmark = false,
  });

  final bool isArabic;
  final double logoSize;
  final bool hideWordmark;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ElAppAnimatedLogo(
          size: logoSize,
          color: colors.foreground,
        ),
        if (!hideWordmark) ...[
          const SizedBox(width: 9),
          Text(
            isArabic ? 'ال أپ' : 'EL APP',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: isArabic ? 0 : 0.7,
              color: colors.foreground,
            ),
          ),
        ],
      ],
    );
  }
}
