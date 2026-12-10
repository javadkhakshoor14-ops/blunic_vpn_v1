import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/i18n.dart';
import '../core/link_parser.dart';
import '../core/models.dart';
import 'connect_button.dart';
import 'theme.dart';
import 'widgets.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final s = AppState.I;
      final p = Pal.of(ctx);
      final connected = s.conn == ConnState.connected;
      String status;
      String hint;
      if (connected) {
        status = t('st_connected');
        hint = t('hint_connected');
      } else if (s.conn == ConnState.connecting) {
        status = t('st_connecting');
        hint = '';
      } else if (s.finding) {
        status = t('st_finding');
        hint = t('hint_finding');
      } else {
        status = t('st_disconnected');
        hint = t('hint_tap');
      }
      return SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            _TopBar(p: p),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 118),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: math.max(0.0, box.maxHeight - 118)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const SizedBox(height: 8),
                        ConnectButton(
                          state: s.conn,
                          busy: s.finding,
                          onTap: s.toggle,
                        ),
                        const SizedBox(height: 6),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 300),
                          style: TextStyle(
                            fontFamily: kFontFamily,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: connected ? p.good : p.text,
                          ),
                          child: Text(status),
                        ),
                        const SizedBox(height: 6),
                        if (connected)
                          _Stats(s: s, p: p)
                        else
                          SizedBox(
                            height: 20,
                            child: Text(hint, style: TextStyle(color: p.dim, fontSize: 13.5)),
                          ),
                        const SizedBox(height: 22),
                        if (s.deadBanner) _DeadBanner(s: s, p: p),
                        _ServerCard(s: s, p: p),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      );
    });
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.p});
  final Pal p;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Row(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.asset('assets/logo.png', width: 30, height: 30),
          ),
          const SizedBox(width: 10),
          Text(kAppName,
              style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.s, required this.p});
  final AppState s;
  final Pal p;

  @override
  Widget build(BuildContext context) {
    final small = TextStyle(color: p.dim, fontSize: 13, fontWeight: FontWeight.w600);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: 20,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.timer_outlined, size: 16, color: p.dim),
            const SizedBox(width: 4),
            Text(s.duration, style: small),
            const SizedBox(width: 14),
            Icon(Icons.arrow_downward_rounded, size: 15, color: p.accent),
            Text(fmtSpeed(s.downSpeed), style: small),
            const SizedBox(width: 10),
            Icon(Icons.arrow_upward_rounded, size: 15, color: p.primary),
            Text(fmtSpeed(s.upSpeed), style: small),
          ],
        ),
      ),
    );
  }
}

class _DeadBanner extends StatelessWidget {
  const _DeadBanner({required this.s, required this.p});
  final AppState s;
  final Pal p;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Glass(
        radius: 18,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        border: p.warn.a(0.5),
        child: Row(
          children: <Widget>[
            Icon(Icons.warning_amber_rounded, color: p.warn),
            const SizedBox(width: 10),
            Expanded(
              child: Text(t('dead_banner'),
                  style: TextStyle(color: p.text, fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
            TextButton(
              onPressed: s.switchNow,
              child: Text(t('dead_switch'), style: TextStyle(color: p.accent)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({required this.s, required this.p});
  final AppState s;
  final Pal p;

  String _location(Probe? pr) {
    if (pr == null || !pr.geoDone) return t('sel_testing');
    if (pr.cc == null && pr.country == null) return t('unknown');
    final name = countryName(pr.cc, pr.country);
    final city = pr.city;
    return (city != null && city.isNotEmpty) ? '$name · $city' : name;
  }

  @override
  Widget build(BuildContext context) {
    final sel = s.selected;
    final pr = (s.probe != null && sel != null && s.probe!.id == sel.id) ? s.probe : null;

    Widget header = Row(
      children: <Widget>[
        Expanded(
          child: Text(t('sel_title'),
              style: TextStyle(color: p.dim, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
        if (sel != null)
          InkResponse(
            onTap: s.probeSelected,
            radius: 20,
            child: Icon(Icons.refresh_rounded, size: 20, color: p.dim),
          ),
      ],
    );

    if (sel == null) {
      return Glass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            header,
            const SizedBox(height: 10),
            Text(t('sel_empty'), style: TextStyle(color: p.text, fontSize: 13.5, height: 1.6)),
          ],
        ),
      );
    }

    // ping chip state
    PingState ps;
    int ms = 0;
    if (s.conn == ConnState.connected && s.liveMs != null) {
      ps = PingState.ok;
      ms = s.liveMs!;
    } else if (pr == null || !pr.pingDone) {
      ps = PingState.testing;
    } else if (pr.ms != null && pr.ms! > 0) {
      ps = PingState.ok;
      ms = pr.ms!;
    } else {
      ps = PingState.fail;
    }

    final cc = pr?.cc ?? flagCodeFromText(sel.info.name);
    final ip = pr?.ip;
    final exit = (s.conn == ConnState.connected && pr != null && pr.exitIp != null) ? pr : null;

    return Glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          header,
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.cardHi, shape: BoxShape.circle),
                child: Text(flagEmoji(cc), style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(sel.info.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.text, fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(_location(pr),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.dim, fontSize: 12.5)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PingChip(state: ps, ms: ms),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(child: _Stat(label: t('lbl_ip'), value: ip ?? (pr != null && pr.geoDone ? t('unknown') : '…'), mono: true, p: p)),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                  label: t('lbl_protocol'),
                  value: '${sel.info.protoLabel} · ${sel.info.net.toUpperCase()}${sel.info.security == 'none' ? '' : ' · ${sel.info.security.toUpperCase()}'}',
                  p: p,
                ),
              ),
            ],
          ),
          if (exit != null) ...<Widget>[
            const SizedBox(height: 10),
            _Stat(
              label: t('lbl_exit'),
              value: '${exit.exitIp}  ${flagEmoji(exit.exitCc)} ${countryName(exit.exitCc, exit.exitCountry)}',
              mono: true,
              p: p,
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.p, this.mono = false});
  final String label;
  final String value;
  final Pal p;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.dark ? Colors.white.a(0.05) : p.primary.a(0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: TextStyle(color: p.dim, fontSize: 11.5)),
          const SizedBox(height: 3),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFamily: mono ? 'monospace' : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
