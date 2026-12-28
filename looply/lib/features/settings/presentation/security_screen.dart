import 'package:material_ui/material_ui.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../../app/navigation/page_transitions.dart';

import '../../../core/localization/app_localization.dart';
import '../../browser/services/browser_security_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../shared/widgets/material_symbols.dart';
import '../../../shared/widgets/material_switch.dart';
import '../../browser/presentation/blocked_sites_screen.dart';
import '../../../shared/widgets/app_loader.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
/// Browser security is protected by the Android device credential / biometrics.
/// No app-specific PIN or password is created.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  bool _checking = true;
  bool _authorized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _authenticateEntry());
    BrowserSecurityService.restore();
  }

  Future<void> _authenticateEntry() async {
    final available = await BrowserSecurityService.canAuthenticateDevice();
    if (!mounted) return;
    if (!available) {
      setState(() => _checking = false);
      showBrowseItSnackbar(context, 
        flutter_material.SnackBar(content: Text(appText('device_lock_required', context))),
      );
      Navigator.of(context).maybePop();
      return;
    }
    final verified = await BrowserSecurityService.authenticateDevice(
      reason: appText('auth_open_security', context),
    );
    if (!mounted) return;
    setState(() { _authorized = verified; _checking = false; });
    if (!verified) Navigator.of(context).maybePop();
  }

  Future<void> _openBlockedSites() async {
    // This route is already inside the authenticated Security screen. Do not
    // show a second system prompt for the same visit.
    if (!_authorized || !mounted) return;
    await Navigator.of(context, rootNavigator: true).push<void>(
      BrowseItSlideUpRoute<void>(builder: (_) => const BlockedSitesScreen()),
    );
  }

  Future<void> _togglePasswordSaving(bool enabled) async {
    if (enabled) {
      final verified = await BrowserSecurityService.authenticateDevice(
        reason: appText('auth_enable_passwords', context),
      );
      if (!verified) return;
    }
    await BrowserSecurityService.setPasswordSavingEnabled(enabled);
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final muted = mutedText(context);
    return Scaffold(
      extendBodyBehindAppBar: false,
      backgroundColor: bg,
      appBar: AppBar(
        flexibleSpace: const FrostedAppBarBackground(),
        forceMaterialTransparency: true,
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: AppBackButton(tooltip: appText('back', context), color: text),
        title: Text(appText('security_title', context), maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: text, fontSize: 22, fontWeight: FontWeight.w600)),
      ),
      body: FrostedAppBarBody(
            toolbarHeight: 64,
            bottomHeight: 0,
            child: SafeArea(
        top: false,
        bottom: true,
        child: _checking
            ? Center(child: BrowseItLoader(size: 32, strokeWidth: 2.2, color: accentColor(context)))
          : !_authorized
              ? const SizedBox.shrink()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  children: [
                    Container(
                      decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)),
                      child: Column(
                        children: [
                          _SecurityTile(
                            icon: AppIcons.shieldCheck,
                            label: appText('device_protection', context),
                            subtitle: appText('device_protection_subtitle', context),
                            showChevron: false,
                          ),
                          Divider(height: 1, indent: 58, endIndent: 14, color: lineColor(context)),
                          _SecurityTile(
                            icon: AppIcons.shield,
                            label: appText('blocked_sites', context),
                            subtitle: appText('blocked_sites_description', context),
                            onTap: _openBlockedSites,
                          ),
                          Divider(height: 1, indent: 58, endIndent: 14, color: lineColor(context)),
                          ValueListenableBuilder<bool>(
                            valueListenable: BrowserSecurityService.passwordSavingEnabled,
                            builder: (context, enabled, _) => _SecurityTile(
                              icon: AppIcons.lockSimple,
                              label: appText('save_passwords', context),
                              subtitle: appText('save_passwords_description', context),
                              trailing: M3ExpressiveSwitch(value: enabled, onChanged: _togglePasswordSaving),
                              showChevron: false,
                              onTap: () => _togglePasswordSaving(!enabled),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(appText('android_auth_note', context),
                        style: TextStyle(color: muted, fontSize: 12, height: 1.45)),
                    ),
                  ],
                ),
      )
          ),
    );
  }
}

class _SecurityTile extends StatelessWidget {
  const _SecurityTile({
    required this.icon, required this.label, this.subtitle, this.trailing,
    this.showChevron = true, this.onTap,
  });
  final IconData icon;
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return SizedBox(
      width: double.infinity,
      child: InkWell(
        onTap: onTap,
        canRequestFocus: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: subtitle == null ? 52 : 68),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Container(width: 36, height: 36, decoration: BoxDecoration(shape: BoxShape.circle, color: pillColor(context)),
                  alignment: Alignment.center, child: AppMaterialIcon(icon, color: text, size: 19)),
                const SizedBox(width: 10),
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min, children: [
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w600)),
                    if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: muted, fontSize: 11.5, height: 1.2))],
                  ])),
                if (trailing != null) trailing!,
                if (showChevron) ...[const SizedBox(width: 6), AppMaterialIcon(AppIcons.caretRight, color: muted, size: 18)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
