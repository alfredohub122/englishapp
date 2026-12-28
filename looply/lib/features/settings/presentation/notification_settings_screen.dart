import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/localization/app_localization.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../shared/widgets/app_loader.dart';
import '../../../shared/widgets/material_switch.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const _keys = <String, String>{
    'notification_ai_title': 'browseit_notification_ai',
    'notification_downloads_title': 'browseit_notification_downloads',
    'notification_browser_title': 'browseit_notification_browser',
  };

  late Future<Map<String, bool>> _settings;
  bool? _permission;

  @override
  void initState() {
    super.initState();
    _settings = _load();
    _refreshPermission();
  }

  Future<Map<String, bool>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    return <String, bool>{
      for (final entry in _keys.entries)
        entry.value: prefs.getBool(entry.value) ?? true,
    };
  }

  Future<void> _refreshPermission() async {
    final allowed = await BrowseItNotifications.hasPermission;
    if (mounted) setState(() => _permission = allowed);
  }

  Future<void> _setEnabled(String key, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, enabled);
    final values = await _load();
    if (mounted) setState(() => _settings = Future<Map<String, bool>>.value(values));

    if (enabled && _permission != true) {
      final granted = await BrowseItNotifications.requestPermission();
      if (!granted) await BrowseItNotifications.openSettings();
      await _refreshPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final permissionButtonBg = isDark
        ? const Color(0xFFF2F2F2)
        : const Color(0xFF2A2A2A);
    final permissionButtonFg = isDark
        ? const Color(0xFF1A1A1A)
        : const Color(0xFFF5F5F5);

    return Scaffold(
      extendBodyBehindAppBar: false,
      backgroundColor: pageBg(context),
      appBar: AppBar(
        flexibleSpace: const FrostedAppBarBackground(),
        forceMaterialTransparency: true,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: AppSvgIcon('back', color: mainText(context)),
        ),
        title: Text(
          appText('notifications', context),
          style: TextStyle(
            color: mainText(context),
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: FrostedAppBarBody(
        toolbarHeight: 56,
        bottomHeight: 0,
        child: FutureBuilder<Map<String, bool>>(
          future: _settings,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(
                child: BrowseItLoader(size: 32, strokeWidth: 3),
              );
            }

            final values = snapshot.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: settingsCardColor(context),
                    borderRadius: BorderRadius.circular(34),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final entry in _keys.entries) ...[
                        if (entry.key != _keys.keys.first)
                          Container(height: 3, color: pageBg(context)),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      appText(entry.key, context),
                                      style: TextStyle(
                                        color: mainText(context),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _description(entry.value, context),
                                      style: TextStyle(
                                        color: mutedText(context),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              M3ExpressiveSwitch(
                                value: values[entry.value] ?? true,
                                onChanged: (value) =>
                                    _setEnabled(entry.value, value),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Material(
                  color: settingsCardColor(context),
                  borderRadius: BorderRadius.circular(28),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          appText('android_permission', context),
                          style: TextStyle(
                            color: mainText(context),
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _permission == true
                              ? appText('android_notification_granted', context)
                              : appText('android_notification_denied', context),
                          style: TextStyle(
                            color: mutedText(context),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: permissionButtonBg,
                              foregroundColor: permissionButtonFg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () async {
                              final granted =
                                  await BrowseItNotifications.requestPermission();
                              if (!granted) {
                                await BrowseItNotifications.openSettings();
                              }
                              await _refreshPermission();
                            },
                            child: Text(
                              _permission == true
                                  ? appText('view_permissions', context)
                                  : appText('enable_notifications', context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _description(String key, BuildContext context) => switch (key) {
        'browseit_notification_ai' =>
          appText('notification_ai_description', context),
        'browseit_notification_downloads' =>
          appText('notification_downloads_description', context),
        _ => appText('notification_browser_description', context),
      };
}
