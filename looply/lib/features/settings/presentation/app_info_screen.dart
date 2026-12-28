import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../browser/navigation/browser_navigation.dart';

import '../../../core/localization/app_localization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/material_symbols.dart';

class AppInfoScreen extends StatelessWidget {
  const AppInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Scaffold(
      extendBodyBehindAppBar: false,
      backgroundColor: pageBg(context),
      appBar: AppBar(
        flexibleSpace: const FrostedAppBarBackground(),
        forceMaterialTransparency: true,
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        leading: AppBackButton(
          tooltip: appText('back', context),
          color: text,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(appText('app_info', context), style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700)),
      ),
      body: FrostedAppBarBody(
            toolbarHeight: 64,
            bottomHeight: 0,
            child: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snapshot) {
          final info = snapshot.data;
          final version = info == null ? '…' : '${info.version} (${info.buildNumber})';
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 30, 20, 32),
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: accentColor(context).withOpacity(.12),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  alignment: Alignment.center,
                  child: AppMaterialIcon(AppIcons.browser, color: accentColor(context), size: 38),
                ),
              ),
              const SizedBox(height: 15),
              Text('BrowseIt', textAlign: TextAlign.center,
                  style: TextStyle(color: text, fontSize: 25, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text('${appText('version', context)} $version', textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12.5)),
              const SizedBox(height: 22),
              Text(appText('about_app_text', context), textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 13, height: 1.55)),
              const SizedBox(height: 28),
              Material(
                color: settingsCardColor(context),
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _AboutRow(
                      title: appText('privacy_policy', context),
                      onTap: () => openOrbitTab(context, 'https://example.com/privacy-policy', title: appText('privacy_policy', context)),
                    ),
                    Divider(height: 1, indent: 16, endIndent: 16, color: lineColor(context)),
                    _AboutRow(
                      title: appText('terms_of_use', context),
                      onTap: () => openOrbitTab(context, 'https://example.com/terms-of-use', title: appText('terms_of_use', context)),
                    ),
                    Divider(height: 1, indent: 16, endIndent: 16, color: lineColor(context)),
                    _AboutRow(
                      title: appText('open_source_licenses', context),
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'BrowseIt',
                        applicationVersion: version,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Ícones Solar por 480 Design · Licença CC BY 4.0',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted.withOpacity(.75), fontSize: 11, height: 1.4),
              ),
              const SizedBox(height: 12),
              Text('BrowseIt', textAlign: TextAlign.center,
                  style: TextStyle(color: muted.withOpacity(.65), fontSize: 11)),
            ],
          );
        },
      )
          ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        title: Text(title, style: TextStyle(color: mainText(context), fontSize: 13.5, fontWeight: FontWeight.w600)),
        trailing: AppSvgIcon('chevron-right', color: mutedText(context), size: 19),
      );
}
