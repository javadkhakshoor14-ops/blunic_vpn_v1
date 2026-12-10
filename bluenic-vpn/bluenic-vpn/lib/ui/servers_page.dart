import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

class ServersPage extends StatelessWidget {
  const ServersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final s = AppState.I;
      final p = Pal.of(ctx);
      String? sub;
      if (s.serversTab == 0 && s.poolSource.isNotEmpty) {
        final when = s.poolUpdated != null ? ' · ${s.ago(s.poolUpdated!)}' : '';
        sub = '${t('srv_source', <String, String>{'s': s.poolSource})}$when';
      }
      return SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(t('srv_title'),
                            style: TextStyle(color: p.text, fontSize: 26, fontWeight: FontWeight.w800)),
                        if (sub != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Directionality(
                              textDirection: Directionality.of(ctx),
                              child: Text(sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.dim, fontSize: 12)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: _Seg(
                index: s.serversTab,
                labels: <String>[t('tab_auto'), t('tab_manual')],
                onChanged: (i) {
                  s.serversTab = i;
                  s.notify();
                },
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: s.serversTab == 0
                    ? const _AutoTab(key: ValueKey<int>(0))
                    : const _ManualTab(key: ValueKey<int>(1)),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _Seg extends StatelessWidget {
  const _Seg({required this.index, required this.labels, required this.onChanged});
  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget btn(int i) {
      final sel = index == i;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: sel ? LinearGradient(colors: <Color>[p.primary, p.accent]) : null,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Text(labels[i],
                style: TextStyle(
                    color: sel ? Colors.white : p.dim, fontSize: 14, fontWeight: FontWeight.w700)),
          ),
        ),
      );
    }

    return Glass(
      radius: 17,
      padding: const EdgeInsets.all(4),
      child: Row(children: <Widget>[btn(0), btn(1)]),
    );
  }
}

// ------------------------------------------------------------------ auto tab
class _AutoTab extends StatelessWidget {
  const _AutoTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final s = AppState.I;
      final p = Pal.of(ctx);
      final items = <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: GradientButton(
                label: t('btn_refresh'),
                icon: Icons.refresh_rounded,
                busy: s.refreshing,
                onTap: s.refreshServers,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GhostButton(
                label: t('btn_retest'),
                icon: Icons.speed_rounded,
                busy: s.retesting,
                onTap: (s.servers.isEmpty || s.refreshing) ? null : () => s.retest(s.servers),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ];

      if (s.refreshing) {
        items.add(ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            minHeight: 3,
            value: s.foundNow == 0 || s.needNow == 0
                ? null
                : (s.foundNow / s.needNow).clamp(0.0, 1.0).toDouble(),
            color: p.accent,
            backgroundColor: p.dim.a(0.2),
          ),
        ));
        items.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Text(
            t('srv_finding', <String, String>{'n': '${s.foundNow}', 'm': '${s.needNow}'}),
            style: TextStyle(color: p.dim, fontSize: 12.5),
          ),
        ));
      } else if (s.listNotice != null) {
        items.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Glass(
            radius: 16,
            padding: const EdgeInsets.all(12),
            border: p.warn.a(0.45),
            child: Row(
              children: <Widget>[
                Icon(Icons.info_outline_rounded, color: p.warn, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(s.listNotice!,
                      style: TextStyle(color: p.text, fontSize: 13, height: 1.5)),
                ),
              ],
            ),
          ),
        ));
      }

      for (final it in s.servers) {
        items.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ServerTile(
            item: it,
            selected: s.selected?.id == it.id,
            onLock: () => s.toggleLock(it),
          ),
        ));
      }
      if (s.refreshing) {
        for (var i = s.servers.length; i < kListSize; i++) {
          items.add(const Padding(padding: EdgeInsets.only(bottom: 10), child: Skeleton()));
        }
      } else if (s.servers.isEmpty) {
        items.add(Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            children: <Widget>[
              Icon(Icons.travel_explore_rounded, size: 52, color: p.dim),
              const SizedBox(height: 12),
              Text(t('srv_empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.dim, fontSize: 14, height: 1.6)),
            ],
          ),
        ));
      }

      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 124),
        children: items,
      );
    });
  }
}

/// One server row: lock, name + badges, ping.
class ServerTile extends StatelessWidget {
  const ServerTile({
    super.key,
    required this.item,
    required this.selected,
    this.onLock,
    this.onDelete,
  });

  final ServerItem item;
  final bool selected;
  final VoidCallback? onLock;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final info = item.info;
    return Glass(
      radius: 18,
      padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 14, 8),
      border: selected ? p.accent.a(0.85) : null,
      color: selected ? p.cardHi : null,
      onTap: () => AppState.I.selectServer(item),
      child: Row(
        children: <Widget>[
          if (onLock != null)
            IconButton(
              tooltip: item.locked ? t('srv_unlock') : t('srv_lock'),
              onPressed: onLock,
              icon: Icon(
                item.locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                color: item.locked ? p.accent : p.dim,
                size: 22,
              ),
            ),
          if (onDelete != null)
            IconButton(
              tooltip: t('man_delete'),
              onPressed: onDelete,
              icon: Icon(Icons.delete_outline_rounded, color: p.dim, size: 22),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(info.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.text, fontSize: 14.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    Badge2(info.protoLabel, color: p.primary),
                    if (info.security != 'none') Badge2(info.security.toUpperCase(), color: p.accent),
                    Badge2(info.net.toUpperCase()),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PingChip(state: item.ping, ms: item.ms),
          if (selected) ...<Widget>[
            const SizedBox(width: 8),
            Icon(Icons.check_circle_rounded, color: p.accent, size: 20),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- manual tab
class _ManualTab extends StatelessWidget {
  const _ManualTab({super.key});

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final text = d?.text ?? '';
    if (text.trim().isEmpty) {
      AppState.I.toast(t('man_none'));
      return;
    }
    await AppState.I.importAndReport(text);
  }

  Future<void> _pickFile() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      List<int>? bytes = f.bytes;
      if (bytes == null && f.path != null) bytes = await File(f.path!).readAsBytes();
      if (bytes == null || bytes.length > 8 * 1024 * 1024) {
        AppState.I.toast(t('man_none'));
        return;
      }
      await AppState.I.importAndReport(utf8.decode(bytes, allowMalformed: true));
    } catch (_) {
      AppState.I.toast(t('man_none'));
    }
  }

  Future<void> _addDialog(BuildContext ctx) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dctx) => AlertDialog(
        title: Text(t('man_dialog_title')),
        content: TextField(
          controller: ctrl,
          minLines: 3,
          maxLines: 6,
          autofocus: true,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            hintText: t('man_dialog_hint'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dctx, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dctx, true), child: Text(t('add'))),
        ],
      ),
    );
    if (ok == true) await AppState.I.importAndReport(ctrl.text);
  }

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final s = AppState.I;
      final p = Pal.of(ctx);
      final items = <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: GradientButton(
                  label: t('man_paste'), icon: Icons.content_paste_rounded, onTap: _paste),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GhostButton(
                  label: t('man_file'), icon: Icons.folder_open_rounded, onTap: _pickFile),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: GhostButton(
                  label: t('man_add'), icon: Icons.add_link_rounded, onTap: () => _addDialog(ctx)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GhostButton(
                label: t('btn_retest'),
                icon: Icons.speed_rounded,
                busy: s.retesting,
                onTap: s.manual.isEmpty ? null : () => s.retest(s.manual),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
      ];
      for (final it in s.manual) {
        items.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ServerTile(
            item: it,
            selected: s.selected?.id == it.id,
            onDelete: () => s.removeManual(it),
          ),
        ));
      }
      if (s.manual.isEmpty) {
        items.add(Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Column(
            children: <Widget>[
              Icon(Icons.inbox_rounded, size: 52, color: p.dim),
              const SizedBox(height: 12),
              Text(t('man_empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.dim, fontSize: 14, height: 1.7)),
            ],
          ),
        ));
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 124),
        children: items,
      );
    });
  }
}
