import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:material_ui/material_ui.dart';

import '../auth_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import 'activity_screen.dart';
import 'ai_models_screen.dart';
import 'app_info_screen.dart';
import 'auth_screen.dart';
import 'blocked_sites_screen.dart';
import 'bookmarks_screen.dart';
import 'downloads_screen.dart';
import 'extensions_screen.dart';
import 'games_screen.dart';
import 'history_screen.dart';
import 'language_screen.dart';
import 'security_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push<void>(CupertinoPageRoute<void>(builder: (_) => page));
  }

  void _openAppearance(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: settingsCardColor(context),
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Aparência', style: TextStyle(color: mainText(sheetContext), fontSize: 21, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              ValueListenableBuilder<ThemeMode>(
                valueListenable: themeController,
                builder: (context, mode, _) => ValueListenableBuilder<bool>(
                  valueListenable: themeController.pureDark,
                  builder: (context, pureDark, __) => Column(
                    children: [
                      _ThemeChoice(label: 'Claro', selected: mode == ThemeMode.light, onTap: () => themeController.setMode(ThemeMode.light)),
                      _ThemeChoice(label: 'Escuro', selected: mode == ThemeMode.dark && !pureDark, onTap: () => themeController.setMode(ThemeMode.dark)),
                      _ThemeChoice(label: 'Preto profundo', selected: mode == ThemeMode.dark && pureDark, onTap: () { themeController.setMode(ThemeMode.dark); themeController.setPureDark(true); }),
                      _ThemeChoice(label: 'Automático', selected: mode == ThemeMode.system, onTap: () => themeController.setMode(ThemeMode.system)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(19, 18, 19, 30),
          children: [
            Text('Perfil', style: TextStyle(color: text, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.6)),
            const SizedBox(height: 17),
            ValueListenableBuilder<LooplyUser?>(
              valueListenable: authController,
              builder: (context, user, _) => _AccountCard(
                user: user,
                onTap: () => _open(context, user == null ? const AuthScreen() : const SettingsScreen()),
              ),
            ),
            const SizedBox(height: 17),
            _ProfileGroup(
              children: [
                _ProfileOption(icon: 'bookmarks', title: 'Favoritos', color: const Color(0xFFE8A11B), onTap: () => _open(context, const BookmarksScreen())),
                _ProfileOption(icon: 'history', title: 'Histórico', color: const Color(0xFF3698D8), onTap: () => _open(context, const HistoryScreen())),
              ],
            ),
            const SizedBox(height: 17),
            _ProfileGroup(
              children: [
                _ProfileOption(icon: 'games', title: 'O meu futebol e jogos', color: const Color(0xFF45AA55), onTap: () => _open(context, const GamesScreen())),
                _ProfileOption(icon: 'music', title: 'Atividade', color: const Color(0xFFE16C82), onTap: () => _open(context, const ActivityScreen())),
                _ProfileOption(icon: 'downloads', title: 'Transferências', color: const Color(0xFF3E9CE8), onTap: () => _open(context, const DownloadsScreen())),
              ],
            ),
            const SizedBox(height: 17),
            _ProfileGroup(
              children: [
                _ProfileOption(icon: 'ai-models', title: 'Modelos de IA', color: const Color(0xFF8466D9), onTap: () => _open(context, const AiModelsScreen())),
                _ProfileOption(icon: 'extensions', title: 'Extensões', color: const Color(0xFFDC8A38), onTap: () => _open(context, const ExtensionsScreen())),
                _ProfileOption(icon: 'security', title: 'Segurança e privacidade', color: const Color(0xFF3B9F8B), onTap: () => _open(context, const SecurityScreen())),
                _ProfileOption(icon: 'shield-check', title: 'Sites bloqueados', color: const Color(0xFF4F80C9), onTap: () => _open(context, const BlockedSitesScreen())),
              ],
            ),
            const SizedBox(height: 17),
            _ProfileGroup(
              children: [
                _ProfileOption(icon: 'theme', title: 'Aparência', color: const Color(0xFF8264C8), onTap: () => _openAppearance(context)),
                _ProfileOption(icon: 'language', title: 'Idioma', color: const Color(0xFF369F9A), onTap: () => _open(context, const LanguageScreen())),
                _ProfileOption(icon: 'settings', title: 'Definições', color: const Color(0xFF5468C7), onTap: () => _open(context, const SettingsScreen())),
                _ProfileOption(icon: 'info', title: 'Sobre o BrowseIt', color: const Color(0xFF7B858F), onTap: () => _open(context, const AppInfoScreen())),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.user, required this.onTap});
  final LooplyUser? user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          CircleAvatar(
            radius: 37,
            backgroundColor: lineColor(context).withOpacity(.45),
            foregroundImage: user?.photoUrl != null ? NetworkImage(user!.photoUrl!) : null,
            child: user?.photoUrl == null ? AppSvgIcon('profile-bold', size: 45, color: muted) : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user == null ? 'Olá' : (user!.displayName?.trim().isNotEmpty == true ? user!.displayName! : 'Olá'),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700, fontStyle: user == null ? FontStyle.italic : FontStyle.normal)),
                const SizedBox(height: 4),
                Text(user == null ? 'Inicie sessão no BrowseIt para sincronizar os dados.' : user!.email,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(border: Border.all(color: text, width: 1.2), borderRadius: BorderRadius.circular(24)),
              child: Text(user == null ? 'Entrar' : 'Conta', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(20)),
        child: Column(children: [for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Padding(padding: const EdgeInsets.only(left: 62), child: Divider(height: 1, thickness: .6, color: lineColor(context).withOpacity(.45))),
          children[i],
        ]]),
      );
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({required this.icon, required this.title, required this.color, required this.onTap});
  final String icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 66,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Row(
              children: [
                AppSvgIcon(icon, size: 29, color: color),
                const SizedBox(width: 16),
                Expanded(child: Text(title, style: TextStyle(color: mainText(context), fontSize: 15.5, fontWeight: FontWeight.w400))),
                AppSvgIcon('chevron-right', size: 19, color: mutedText(context)),
              ],
            ),
          ),
        ),
      );
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () { onTap(); Navigator.of(context).pop(); },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(color: mainText(context), fontSize: 15))),
            if (selected) AppSvgIcon('heart-filled', size: 19, color: accentColor(context)),
          ]),
        ),
      );
}
