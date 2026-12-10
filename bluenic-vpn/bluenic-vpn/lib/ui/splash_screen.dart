import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import 'theme.dart';
import 'widgets.dart';

/// Loading screen: big app name on top, "designed by" line below it.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final fade = CurvedAnimation(parent: _in, curve: Curves.easeOutCubic);
    return AppBackground(
      child: SafeArea(
        child: Column(
          children: <Widget>[
            const Spacer(flex: 3),
            FadeTransition(
              opacity: fade,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.85, end: 1).animate(fade),
                child: SizedBox(
                  width: 168,
                  height: 168,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      AnimatedBuilder(
                        animation: _spin,
                        builder: (context, _) => CustomPaint(
                          size: const Size(168, 168),
                          painter: _OrbitPainter(_spin.value, p.primary, p.accent),
                        ),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: Image.asset('assets/logo.png', width: 104, height: 104),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 30),
            FadeTransition(
              opacity: fade,
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (rect) => LinearGradient(
                  colors: <Color>[p.dark ? Colors.white : p.text, p.accent],
                ).createShader(rect),
                child: Text(
                  t('splash_title'),
                  style: const TextStyle(
                    fontSize: 46,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeTransition(
              opacity: fade,
              child: Text(
                t('splash_tag'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14.5, color: p.dim, fontWeight: FontWeight.w500),
              ),
            ),
            const Spacer(flex: 4),
            SizedBox(
              width: 150,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  color: p.accent,
                  backgroundColor: p.dim.a(0.25),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(t('splash_loading'), style: TextStyle(fontSize: 12.5, color: p.dim)),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.t, this.c1, this.c2);
  final double t;
  final Color c1;
  final Color c2;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 4;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = c1.a(0.35),
    );
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: <Color>[c2.a(0), c2, c1],
        stops: const <double>[0.0, 0.7, 1.0],
      ).createShader(rect);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(t * 2 * math.pi);
    canvas.drawArc(rect, 0, math.pi * 1.3, false, arc);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter old) => old.t != t;
}
