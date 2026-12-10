import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import 'theme.dart';
import 'widgets.dart';

/// Split tunnelling: checked apps use the VPN, unchecked apps bypass it.
class AppsPage extends StatefulWidget {
  const AppsPage({super.key});

  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  List<AppEntry>? _apps;
  String _q = '';
  bool _showSystem = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await Native.listApps();
    if (!mounted) return;
    setState(() => _apps = l);
  }

  List<AppEntry> _filtered() {
    final q = _q.trim().toLowerCase();
    return (_apps ?? <AppEntry>[]).where((a) {
      if (!_showSystem && a.system) return false;
      if (q.isEmpty) return true;
      return a.name.toLowerCase().contains(q) || a.pkg.toLowerCase().contains(q);
    }).toList();
  }

  void _toggle(String pkg) {
    final e = Set<String>.of(AppState.I.excluded);
    if (!e.remove(pkg)) e.add(pkg);
    AppState.I.setExcluded(e);
  }

  void _setAll(List<AppEntry> list, bool included) {
    final e = Set<String>.of(AppState.I.excluded);
    for (final a in list) {
      if (included) {
        e.remove(a.pkg);
      } else {
        e.add(a.pkg);
      }
    }
    AppState.I.setExcluded(e);
  }

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final s = AppState.I;
      final p = Pal.of(ctx);
      final list = _filtered();
      return AppBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(t('apps_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          body: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(t('apps_hint'),
                    style: TextStyle(color: p.dim, fontSize: 13, height: 1.7)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: InputDecoration(
                    hintText: t('apps_search'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: p.card,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: p.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: p.border),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(t('apps_system'),
                          style: TextStyle(color: p.text, fontSize: 13)),
                    ),
                    Switch(
                      value: _showSystem,
                      onChanged: (v) => setState(() => _showSystem = v),
                      activeColor: Colors.white,
                      activeTrackColor: p.primary,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Row(
                  children: <Widget>[
                    TextButton(
                      onPressed: () => _setAll(list, true),
                      child: Text(t('apps_all'), style: TextStyle(color: p.accent)),
                    ),
                    TextButton(
                      onPressed: () => _setAll(list, false),
                      child: Text(t('apps_none'), style: TextStyle(color: p.accent)),
                    ),
                    const Spacer(),
                    Text(t('set_split_sub', <String, String>{'n': '${s.excluded.length}'}),
                        style: TextStyle(color: p.dim, fontSize: 12)),
                  ],
                ),
              ),
              Expanded(
                child: _apps == null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            CircularProgressIndicator(color: p.accent),
                            const SizedBox(height: 14),
                            Text(t('apps_loading'), style: TextStyle(color: p.dim)),
                          ],
                        ),
                      )
                    : list.isEmpty
                        ? Center(child: Text(t('apps_empty'), style: TextStyle(color: p.dim)))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                            itemExtent: 64,
                            itemCount: list.length,
                            itemBuilder: (c, i) {
                              final a = list[i];
                              final inTunnel = !s.excluded.contains(a.pkg);
                              return InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _toggle(a.pkg),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  child: Row(
                                    children: <Widget>[
                                      _AppIcon(pkg: a.pkg),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: <Widget>[
                                            Text(a.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    color: p.text,
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w600)),
                                            Directionality(
                                              textDirection: TextDirection.ltr,
                                              child: Text(a.pkg,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(color: p.dim, fontSize: 11)),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Checkbox(
                                        value: inTunnel,
                                        activeColor: p.primary,
                                        onChanged: (_) => _toggle(a.pkg),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.pkg});
  final String pkg;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return SizedBox(
      width: 40,
      height: 40,
      child: FutureBuilder<Uint8List?>(
        future: Native.appIcon(pkg),
        builder: (c, snap) {
          final d = snap.data;
          if (d == null) {
            return Container(
              decoration: BoxDecoration(
                color: p.cardHi,
                borderRadius: BorderRadius.circular(10),
              ),
            );
          }
          return Image.memory(d, width: 40, height: 40, gaplessPlayback: true);
        },
      ),
    );
  }
}
