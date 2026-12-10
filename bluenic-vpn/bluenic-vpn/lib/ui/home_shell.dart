import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import 'home_page.dart';
import 'servers_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// Three pages side by side: settings | connect | servers.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final PageController _pc = PageController(initialPage: 1);
  int _page = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppState.I.navigate = _go;
    Native.listenShared(_checkShared);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkShared());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppState.I.navigate = null;
    _pc.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkShared();
  }

  Future<void> _checkShared() async {
    final text = await Native.takeShared();
    if (text != null && text.trim().isNotEmpty) {
      await AppState.I.handleShared(text);
    }
  }

  void _go(int i) {
    if (_pc.hasClients) {
      _pc.animateToPage(i,
          duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dir = Directionality.of(context);
    Widget wrap(Widget w) => Directionality(textDirection: dir, child: _Keep(child: w));
    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: <Widget>[
            // Physical order is always settings | connect | servers, in any language.
            Directionality(
              textDirection: TextDirection.ltr,
              child: PageView(
                controller: _pc,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (i) => setState(() => _page = i),
                children: <Widget>[
                  wrap(const SettingsPage()),
                  wrap(const HomePage()),
                  wrap(const ServersPage()),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: _NavBar(index: _page, onTap: _go),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Keep extends StatefulWidget {
  const _Keep({required this.child});
  final Widget child;

  @override
  State<_Keep> createState() => _KeepState();
}

class _KeepState extends State<_Keep> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap});
  final int index;
  final void Function(int) onTap;

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final p = Pal.of(ctx);
      final bottom = MediaQuery.of(ctx).padding.bottom;
      Widget item(int i, IconData icon, String label) {
        final sel = index == i;
        return Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              height: 48,
              decoration: BoxDecoration(
                gradient: sel ? LinearGradient(colors: <Color>[p.primary, p.accent]) : null,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(icon, size: 22, color: sel ? Colors.white : p.dim),
                  if (sel) ...<Widget>[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }

      return Container(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottom),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[p.bg0.a(0), p.bg0.a(0.94)],
          ),
        ),
        child: Glass(
          radius: 26,
          padding: const EdgeInsets.all(6),
          color: p.dark ? const Color(0xFF111B3E) : Colors.white,
          child: Row(
            children: <Widget>[
              item(0, Icons.tune_rounded, t('nav_settings')),
              item(1, Icons.shield_rounded, t('nav_home')),
              item(2, Icons.dns_rounded, t('nav_servers')),
            ],
          ),
        ),
      );
    });
  }
}
