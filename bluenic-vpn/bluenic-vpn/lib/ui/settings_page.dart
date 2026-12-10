import 'package:flutter/material.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import 'apps_page.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _customSources(BuildContext ctx) async {
    final s = AppState.I;
    final ctrl = TextEditingController(text: s.customSources.join('\n'));
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dctx) => AlertDialog(
        title: Text(t('custom_title')),
        content: TextField(
          controller: ctrl,
          minLines: 4,
          maxLines: 8,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            hintText: t('custom_hint'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dctx, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dctx, true), child: Text(t('save'))),
        ],
      ),
    );
    if (ok == true) {
      final lines = ctrl.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.startsWith('http://') || e.startsWith('https://'))
          .toList();
      await s.setCustomSources(lines);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obs(builder: (ctx) {
      final s = AppState.I;
      final p = Pal.of(ctx);
      final ex = s.excluded.length;
      final status = s.poolUpdated != null
          ? '${s.ago(s.poolUpdated!)}${s.poolSource.isEmpty ? '' : ' · ${s.poolSource}'}'
          : t('set_status_none');

      return SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 124),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 18),
              child: Text(t('nav_settings'),
                  style: TextStyle(color: p.text, fontSize: 26, fontWeight: FontWeight.w800)),
            ),
            _Section(title: t('set_conn'), children: <Widget>[
              _Tile(
                icon: Icons.apps_rounded,
                title: t('set_split'),
                subtitle: ex == 0
                    ? t('set_split_none')
                    : t('set_split_sub', <String, String>{'n': '$ex'}),
                trailing: Icon(Icons.chevron_right_rounded, color: p.dim),
                onTap: () => Navigator.of(ctx)
                    .push(MaterialPageRoute<void>(builder: (_) => const AppsPage())),
              ),
              _SwitchTile(
                icon: Icons.bolt_rounded,
                title: t('set_autoconnect'),
                subtitle: t('set_autoconnect_sub'),
                value: s.autoConnect,
                onChanged: s.setAutoConnect,
              ),
              _SwitchTile(
                icon: Icons.swap_horiz_rounded,
                title: t('set_autoswitch'),
                subtitle: t('set_autoswitch_sub'),
                value: s.autoSwitch,
                onChanged: s.setAutoSwitch,
              ),
              _Tile(
                icon: Icons.vpn_lock_rounded,
                title: t('set_vpn_settings'),
                subtitle: t('set_vpn_settings_sub'),
                trailing: Icon(Icons.open_in_new_rounded, size: 18, color: p.dim),
                onTap: Native.openVpnSettings,
              ),
            ]),
            _Section(title: t('set_sources'), children: <Widget>[
              _Tile(
                icon: Icons.cloud_sync_rounded,
                title: t('set_status'),
                subtitle: status,
              ),
              _Tile(
                icon: Icons.add_link_rounded,
                title: t('set_custom'),
                subtitle: s.customSources.isEmpty
                    ? t('set_custom_sub')
                    : '${s.customSources.length} URL',
                trailing: Icon(Icons.chevron_right_rounded, color: p.dim),
                onTap: () => _customSources(ctx),
              ),
              _Tile(
                icon: Icons.delete_sweep_rounded,
                title: t('set_clear'),
                subtitle: t('set_clear_sub'),
                onTap: s.clearCache,
              ),
            ]),
            _Section(title: t('set_appearance'), children: <Widget>[
              _ChoiceTile(
                icon: Icons.contrast_rounded,
                title: t('set_theme'),
                options: <String>[t('theme_dark'), t('theme_light'), t('theme_system')],
                index: s.themeMode == ThemeMode.dark ? 0 : (s.themeMode == ThemeMode.light ? 1 : 2),
                onChanged: (i) => s.setTheme(
                    i == 0 ? ThemeMode.dark : (i == 1 ? ThemeMode.light : ThemeMode.system)),
              ),
              _ChoiceTile(
                icon: Icons.translate_rounded,
                title: t('set_lang'),
                options: <String>[t('lang_fa'), t('lang_en')],
                index: s.lang == 'fa' ? 0 : 1,
                onChanged: (i) => s.setLang(i == 0 ? 'fa' : 'en'),
              ),
            ]),
            _Section(title: t('set_about'), children: <Widget>[
              _Tile(
                icon: Icons.groups_rounded,
                title: t('dev_label'),
                subtitle: t('dev_name'),
              ),
              _Tile(
                icon: Icons.language_rounded,
                title: t('site_label'),
                subtitle: 'blunic.ir',
                trailing: Icon(Icons.open_in_new_rounded, size: 18, color: p.dim),
                onTap: () => Native.openUrl(kWebsite),
              ),
              _Tile(
                icon: Icons.info_outline_rounded,
                title: t('ver_label'),
                subtitle: '$kAppName  v$kAppVersion',
              ),
            ]),
            Glass(
              radius: 20,
              border: p.warn.a(0.4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.shield_moon_outlined, color: p.warn, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(t('notice_title'),
                            style: TextStyle(
                                color: p.text, fontSize: 14, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(t('notice_body'),
                            style: TextStyle(color: p.dim, fontSize: 12.5, height: 1.7)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 1, thickness: 1, color: p.border));
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Text(title,
                style: TextStyle(color: p.accent, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          Glass(padding: EdgeInsets.zero, child: Column(children: rows)),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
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
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: <Widget>[
            _IconBubble(icon: icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title,
                      style: TextStyle(color: p.text, fontSize: 14.5, fontWeight: FontWeight.w600)),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(subtitle!,
                          style: TextStyle(color: p.dim, fontSize: 12.5, height: 1.4)),
                    ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return _Tile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeColor: Colors.white,
        activeTrackColor: p.primary,
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    required this.options,
    required this.index,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final List<String> options;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _IconBubble(icon: icon),
              const SizedBox(width: 14),
              Text(title,
                  style: TextStyle(color: p.text, fontSize: 14.5, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              for (var i = 0; i < options.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(end: i == options.length - 1 ? 0 : 8),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: i == index
                              ? LinearGradient(colors: <Color>[p.primary, p.accent])
                              : null,
                          color: i == index ? null : p.cardHi.a(p.dark ? 0.6 : 1),
                          borderRadius: BorderRadius.circular(13),
                          border: i == index ? null : Border.all(color: p.border),
                        ),
                        child: Text(options[i],
                            style: TextStyle(
                                color: i == index ? Colors.white : p.dim,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IconBubble extends StatelessWidget {
  const _IconBubble({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: p.primary.a(p.dark ? 0.20 : 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: p.dark ? p.accent : p.primary),
    );
  }
}
