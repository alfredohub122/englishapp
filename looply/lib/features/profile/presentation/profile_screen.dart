import 'package:flutter/material.dart';

import '../../auth/data/auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/animations/staggered_entry.dart';
import '../../../app/navigation/page_transitions.dart';
import '../../account/presentation/account_screen.dart';
import 'activity_screen.dart';
import '../../auth/presentation/auth_screen.dart';
import '../../browser/presentation/bookmarks_screen.dart';
import '../../files/presentation/downloads_screen.dart';
import '../../settings/presentation/error_reports_screen.dart';
import '../../browser/presentation/extensions_screen.dart';
import '../../games/presentation/games_screen.dart';
import '../../browser/presentation/history_screen.dart';
import '../../settings/presentation/settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.isActive = true});
  final bool isActive;

  void _open(BuildContext context, Widget page) => Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<LooplyUser?>(
    valueListenable: authController,
    builder: (context, user, _) => Scaffold(
      backgroundColor: pageBg(context),
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 30), children: [
        StaggeredTabItem(active: isActive, index: 0, child: Text(appText('profile', context), style: TextStyle(color: mainText(context), fontSize: 29, fontWeight: FontWeight.w800, letterSpacing: -.5))),
        const SizedBox(height: 16),
        StaggeredTabItem(active: isActive, index: 1, child: _AccountCard(user: user, onTap: () => _open(context, user == null ? const AuthScreen() : const AccountScreen()))),
        const SizedBox(height: 13),
        if (user != null) StaggeredTabItem(active: isActive, index: 2, child: _ProfileGroup(children: [
          _ProfileOption(icon: 'mail', title: appText('notifications', context), onTap: () => _open(context, const NotificationsScreen())),
        ])),
        const SizedBox(height: 17),
        StaggeredTabItem(active: isActive, index: 3, child: _ProfileGroup(children: [
          _ProfileOption(icon: 'bookmarks', title: appText('favorites', context), onTap: () => _open(context, const BookmarksScreen())),
          _ProfileOption(icon: 'history', title: appText('history', context), onTap: () => _open(context, const HistoryScreen())),
          _ProfileOption(icon: 'activity', title: appText('browser_activity', context), onTap: () => _open(context, const ActivityScreen())),
          _ProfileOption(icon: 'downloads', title: appText('downloads', context), onTap: () => _open(context, const DownloadsScreen())),
          _ProfileOption(icon: 'extensions', title: appText('extensions', context), onTap: () => _open(context, const ExtensionsScreen())),
          _ProfileOption(icon: 'games', title: appText('games', context), onTap: () => _open(context, const GamesScreen())),
          _ProfileOption(icon: 'settings', title: appText('settings', context), onTap: () => _open(context, const SettingsScreen())),
        ])),
        const SizedBox(height: 12),
        StaggeredTabItem(active: isActive, index: 4, child: _ProfileGroup(children: [
          _ProfileOption(icon: 'warning', title: appText('error_reports', context), onTap: () => _open(context, const ErrorReportsScreen())),
        ])),
      ])),
    ),
  );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.user, required this.onTap});
  final LooplyUser? user;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: onTap, child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(28)), child: Row(children: [
    ClipOval(child: SizedBox(width: 68, height: 68, child: user?.photoUrl != null && user!.photoUrl!.isNotEmpty ? Image.network(user!.photoUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _fallback(context)) : _fallback(context))),
    const SizedBox(width: 14),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(user == null ? appText('hello', context) : (user!.displayName?.trim().isNotEmpty == true ? user!.displayName! : appText('my_account', context)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),
      Text(user == null ? appText('sign_in_to_sync', context) : user!.email, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 11.5)),
    ])),
    const SizedBox(width: 8),
    Container(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9), decoration: BoxDecoration(border: Border.all(color: mainText(context), width: 1), borderRadius: BorderRadius.circular(99)), child: Text(user == null ? appText('enter', context) : appText('account', context), style: TextStyle(color: mainText(context), fontSize: 12, fontWeight: FontWeight.w800))),
  ])));
  Widget _fallback(BuildContext context) => Container(color: pillColor(context), alignment: Alignment.center, child: AppSvgIcon('profile-bold', size: 40, color: mutedText(context)));
}

class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(28)), clipBehavior: Clip.antiAlias, child: Column(children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) Container(height: 3, color: pageBg(context)), children[i]]]));
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({required this.icon, required this.title, required this.onTap});
  final String icon, title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: SizedBox(height: 58, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15), child: Row(children: [AppSvgIcon(icon, size: 24, preserveDuotone: true), const SizedBox(width: 15), Expanded(child: Text(title, style: TextStyle(color: mainText(context), fontSize: 14))), AppSvgIcon('chevron-right', size: 18, color: mutedText(context))]))));
}