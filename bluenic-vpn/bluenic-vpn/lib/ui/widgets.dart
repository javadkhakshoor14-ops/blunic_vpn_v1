import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import 'theme.dart';

/// Rebuilds whenever [AppState] changes.
class Obs extends StatelessWidget {
  const Obs({super.key, required this.builder});
  final Widget Function(BuildContext context) builder;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(animation: AppState.I, builder: (c, _) => builder(c));
  }
}

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[p.bg1, p.bg0],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned(
            top: -150,
            left: -90,
            child: IgnorePointer(child: _Glow(color: p.primary.a(p.dark ? 0.34 : 0.20), size: 380)),
          ),
          Positioned(
            bottom: -170,
            right: -110,
            child: IgnorePointer(child: _Glow(color: p.accent.a(p.dark ? 0.15 : 0.12), size: 400)),
          ),
          child,
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: <Color>[color, color.a(0)]),
      ),
    );
  }
}

/// Soft translucent surface used for every card.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.onTap,
    this.border,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final Color? border;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final br = BorderRadius.circular(radius);
    return Material(
      color: color ?? p.card,
      shape: RoundedRectangleBorder(borderRadius: br, side: BorderSide(color: border ?? p.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

Color pingColor(Pal p, int ms) {
  if (ms < 300) return p.good;
  if (ms < 800) return p.warn;
  return const Color(0xFFFF8A4C);
}

class PingChip extends StatelessWidget {
  const PingChip({super.key, required this.state, required this.ms});
  final PingState state;
  final int ms;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    switch (state) {
      case PingState.idle:
        return Text('—', style: TextStyle(color: p.dim, fontSize: 14));
      case PingState.testing:
        return SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
        );
      case PingState.fail:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: p.bad.a(0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(Icons.close_rounded, size: 15, color: p.bad),
        );
      case PingState.ok:
        final c = pingColor(p, ms);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: c.a(0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text('$ms ms',
                style: TextStyle(color: c, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        );
    }
  }
}

class Badge2 extends StatelessWidget {
  const Badge2(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = color ?? p.dim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: c.a(0.45)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(text, style: TextStyle(color: c, fontSize: 10.5, fontWeight: FontWeight.w600)),
    );
  }
}

class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final br = BorderRadius.circular(16);
    return Opacity(
      opacity: onTap == null && !busy ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: <Color>[p.primary, p.accent]),
            borderRadius: br,
            boxShadow: <BoxShadow>[
              BoxShadow(color: p.primary.a(0.35), blurRadius: 18, offset: const Offset(0, 6)),
            ],
          ),
          child: InkWell(
            onTap: busy ? null : onTap,
            borderRadius: br,
            child: SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  else
                    Icon(icon, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700),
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

class GhostButton extends StatelessWidget {
  const GhostButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Opacity(
      opacity: onTap == null && !busy ? 0.5 : 1,
      child: Glass(
        radius: 16,
        padding: EdgeInsets.zero,
        onTap: busy ? null : onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (busy)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
                )
              else
                Icon(icon, color: p.accent, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pulsing placeholder row shown while servers are being found.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 64});
  final double height;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 0.9).animate(_c),
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.border),
        ),
        child: Row(
          children: <Widget>[
            const SizedBox(width: 16),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: p.cardHi, shape: BoxShape.circle),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Container(
                height: 12,
                decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(6)),
              ),
            ),
            const SizedBox(width: 60),
          ],
        ),
      ),
    );
  }
}

String fmtSpeed(int bytesPerSec) {
  if (bytesPerSec < 1024) return '$bytesPerSec B/s';
  if (bytesPerSec < 1024 * 1024) return '${(bytesPerSec / 1024).toStringAsFixed(0)} KB/s';
  return '${(bytesPerSec / 1048576).toStringAsFixed(1)} MB/s';
}
