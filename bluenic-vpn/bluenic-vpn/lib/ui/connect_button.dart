import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/models.dart';
import 'theme.dart';

/// The one memorable element of the app: a power button wrapped in rings that
/// idle, spin while connecting and ripple outwards while connected.
class ConnectButton extends StatefulWidget {
  const ConnectButton({super.key, required this.state, required this.busy, required this.onTap});

  final ConnState state;
  final bool busy;
  final VoidCallback onTap;

  @override
  State<ConnectButton> createState() => _ConnectButtonState();
}

class _ConnectButtonState extends State<ConnectButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();
  bool _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final st = widget.state;
    final on = st == ConnState.connected;
    final working = st == ConnState.connecting || widget.busy;
    final Color c1 = on ? p.good : p.primary;
    final Color c2 = on ? p.accent : (working ? p.accent : p.primary);
    final List<Color> faceColors = on
        ? <Color>[p.good, p.accent]
        : (working
            ? <Color>[p.primary, p.accent]
            : (p.dark
                ? <Color>[const Color(0xFF22305E), const Color(0xFF141E42)]
                : <Color>[const Color(0xFFFFFFFF), const Color(0xFFE4ECFF)]));
    final Color icon = (on || working) ? Colors.white : (p.dark ? p.dim : p.primary);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.95 : 1,
        duration: const Duration(milliseconds: 120),
        child: SizedBox(
          width: 240,
          height: 240,
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              return CustomPaint(
                painter: _RingPainter(
                  t: _c.value,
                  connected: on,
                  working: working,
                  c1: c1,
                  c2: c2,
                  idle: p.dark ? Colors.white.a(0.10) : p.primary.a(0.16),
                ),
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    width: 142,
                    height: 142,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: faceColors,
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: (on ? p.good : p.primary).a(on || working ? 0.55 : 0.18),
                          blurRadius: on || working ? 38 : 22,
                          spreadRadius: on ? 4 : 0,
                        ),
                      ],
                    ),
                    child: Icon(Icons.power_settings_new_rounded, size: 62, color: icon),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.t,
    required this.connected,
    required this.working,
    required this.c1,
    required this.c2,
    required this.idle,
  });

  final double t;
  final bool connected;
  final bool working;
  final Color c1;
  final Color c2;
  final Color idle;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;

    // static rings
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = connected ? c1.a(0.35) : idle;
    canvas.drawCircle(c, r * 0.76, ring);
    canvas.drawCircle(c, r * 0.90, ring..color = connected ? c1.a(0.18) : idle.a(0.5));

    if (working) {
      final rect = Rect.fromCircle(center: Offset.zero, radius: r * 0.83);
      final sweep = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: <Color>[c2.a(0), c2, c1],
          stops: const <double>[0.0, 0.75, 1.0],
        ).createShader(rect);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(t * 2 * math.pi);
      canvas.drawArc(rect, 0, math.pi * 1.5, false, sweep);
      canvas.restore();
    }

    if (connected) {
      for (var k = 0; k < 3; k++) {
        final ph = (t + k / 3) % 1.0;
        final ripple = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = c1.a((1 - ph) * 0.35);
        canvas.drawCircle(c, r * (0.62 + 0.38 * ph), ripple);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => true;
}
