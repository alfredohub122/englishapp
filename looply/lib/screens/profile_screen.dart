import 'package:material_ui/material_ui.dart';
import '../shell/slide_up_push_route.dart';

import '../auth_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/staggered_tab_item.dart';
import 'error_reports_screen.dart';
import 'activity_screen.dart';
import 'auth_screen.dart';
import 'bookmarks_screen.dart';
import 'downloads_screen.dart';
import 'extensions_screen.dart';
import 'history_screen.dart';
import 'games_screen.dart';
import 'settings_screen.dart';
import 'news_compose_screen.dart';
import 'account_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.isActive = true});

  final bool isActive;

  void _open(BuildContext context, Widget page) => Navigator.of(context).push<void>(
        BrowseItSlideUpRoute<void>(builder: (_) => page),
      );

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    return Scaffold(
      backgroundColor: pageBg(context),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(19, 18, 19, 30),
          children: [
            StaggeredTabItem(active: isActive, index: 0, child: Row(children: [
              Expanded(child: Text('Perfil', style: TextStyle(color: text, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.6))),
              ValueListenableBuilder<LooplyUser?>(valueListenable: authController, builder: (context, user, _) => user == null ? const SizedBox.shrink() : IconButton(
                tooltip: 'Criar publicação',
                onPressed: () => _open(context, const NewsComposeScreen()),
                icon: AppSvgIcon('add', color: text, size: 25),
              )),
            ])),
            const SizedBox(height: 17),
            StaggeredTabItem(
              active: isActive,
              index: 1,
              child: ValueListenableBuilder<LooplyUser?>(
                valueListenable: authController,
                builder: (context, user, _) => _AccountCard(
                  user: user,
                  onTap: () => _open(context, user == null ? const AuthScreen() : const AccountScreen()),
                ),
              ),
            ),
            const SizedBox(height: 18),
            StaggeredTabItem(active: isActive, index: 2, child: ValueListenableBuilder<LooplyUser?>(
              valueListenable: authController,
              builder: (context, user, _) => _ProfileGroup(children: [
                if (user != null) _ProfileOption(icon: 'document-text', title: 'Minhas publicações', onTap: () => _open(context, const MyPostsScreen())),
                if (user != null) _ProfileOption(icon: 'chart-2', title: 'Analytics', onTap: () => _open(context, const AnalyticsScreen())),
                _ProfileOption(icon: 'bookmarks', title: 'Favoritos', onTap: () => _open(context, const BookmarksScreen())),
                _ProfileOption(icon: 'history', title: 'Histórico', onTap: () => _open(context, const HistoryScreen())),
                _ProfileOption(icon: 'activity', title: 'Atividade do navegador', onTap: () => _open(context, const ActivityScreen())),
                _ProfileOption(icon: 'downloads', title: 'Transferências', onTap: () => _open(context, const DownloadsScreen())),
                _ProfileOption(icon: 'extensions', title: 'Extensões', onTap: () => _open(context, const ExtensionsScreen())),
                _ProfileOption(icon: 'games', title: 'Jogos', onTap: () => _open(context, const GamesScreen())),
                _ProfileOption(icon: 'settings', title: 'Definições', onTap: () => _open(context, const SettingsScreen())),
              ]),
            )),
            const SizedBox(height: 12),
            StaggeredTabItem(active: isActive, index: 3, child: _ProfileGroup(children: [
              _ProfileOption(icon: 'warning', title: 'Relatórios de erros', onTap: () => _open(context, const ErrorReportsScreen())),
            ])),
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
      child: Row(children: [
        CircleAvatar(
          radius: 37,
          backgroundColor: lineColor(context).withOpacity(.45),
          foregroundImage: user?.photoUrl != null ? NetworkImage(user!.photoUrl!) : null,
          child: user?.photoUrl == null ? AppSvgIcon('profile-bold', size: 45, preserveDuotone: true) : null,
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(user == null ? 'Olá' : (user!.displayName?.trim().isNotEmpty == true ? user!.displayName! : 'Olá'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700, fontStyle: user == null ? FontStyle.italic : FontStyle.normal)),
          const SizedBox(height: 4),
          Text(user == null ? 'Inicie sessão no BrowseIt para sincronizar os dados.' : user!.email, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 12.5, height: 1.35)),
        ])),
        const SizedBox(width: 10),
        GestureDetector(onTap: onTap, child: Container(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9), decoration: BoxDecoration(border: Border.all(color: text, width: 1.2), borderRadius: BorderRadius.circular(24)), child: Text(user == null ? 'Entrar' : 'Conta', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)))),
      ]),
    );
  }
}

class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(34)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Padding(padding: const EdgeInsets.only(left: 62), child: Divider(height: 1, thickness: .6, color: lineColor(context).withOpacity(.45))),
            children[i],
          ],
        ]),
      );
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({required this.icon, required this.title, required this.onTap});
  final String icon, title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(height: 62, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15), child: Row(children: [
          AppSvgIcon(icon, size: 27, preserveDuotone: true),
          const SizedBox(width: 16),
          Expanded(child: Text(title, style: TextStyle(color: mainText(context), fontSize: 15.5, fontWeight: FontWeight.w400))),
          AppSvgIcon('chevron-right', size: 19, color: mutedText(context)),
        ]))),
      );
}
