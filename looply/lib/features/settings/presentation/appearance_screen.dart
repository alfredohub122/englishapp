import 'package:flutter/material.dart';

import '../../home/data/home_appearance_preferences.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/material_switch.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: false,
        backgroundColor: pageBg(context),
        appBar: AppBar(
          flexibleSpace: const FrostedAppBarBackground(),
          forceMaterialTransparency: true,
          toolbarHeight: 64,
          backgroundColor: Colors.transparent,
          foregroundColor: mainText(context),
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: AppSvgIcon('back', color: mainText(context)),
          ),
          title: Text(appText('appearance', context), style: TextStyle(color: mainText(context), fontSize: 22, fontWeight: FontWeight.w500)),
        ),
        body: FrostedAppBarBody(
            toolbarHeight: 64,
            bottomHeight: 0,
            child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
              child: Text(
                appText('home_appearance_customization', context),
                style: TextStyle(color: mutedText(context), fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: .15),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: homeSitesVisible,
              builder: (context, visible, _) => Container(
                width: double.infinity,
                decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(30)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setHomeSitesVisible(!visible),
                  canRequestFocus: false,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      child: Row(children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(color: pillColor(context), shape: BoxShape.circle),
                          child: Center(child: AppSvgIcon('global', size: 22, color: mainText(context))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(appText('show_sites_section', context), style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text(
                                appText('show_sites_description', context),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.1),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        M3ExpressiveSwitch(value: visible, onChanged: setHomeSitesVisible),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            ValueListenableBuilder<bool>(
              valueListenable: homeHeaderWallpaperVisible,
              builder: (context, visible, _) => Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: settingsCardColor(context),
                  borderRadius: BorderRadius.circular(30),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setHomeHeaderWallpaperVisible(!visible),
                  canRequestFocus: false,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: pillColor(context),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: AppSvgIcon(
                                'image',
                                size: 22,
                                color: mainText(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  appText('show_header_wallpaper', context),
                                  style: TextStyle(
                                    color: mainText(context),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  appText('show_header_wallpaper_description', context),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: mutedText(context),
                                    fontSize: 11.5,
                                    height: 1.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          M3ExpressiveSwitch(
                            value: visible,
                            onChanged: setHomeHeaderWallpaperVisible,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        )
          ),
      );
}