import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' as material_ui show ThemeMode;

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/material_switch.dart';

class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: themeController,
      builder: (context, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final navBarColor = softColor(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: isDark
              ? SystemUiOverlayStyle.light.copyWith(
                  statusBarColor: pageBg(context),
                  statusBarIconBrightness: Brightness.light,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarIconBrightness: Brightness.light,
                  systemNavigationBarDividerColor: Colors.transparent,
                  systemNavigationBarContrastEnforced: false,
                )
              : SystemUiOverlayStyle.dark.copyWith(
                  statusBarColor: pageBg(context),
                  statusBarIconBrightness: Brightness.dark,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarIconBrightness: Brightness.dark,
                  systemNavigationBarDividerColor: Colors.transparent,
                  systemNavigationBarContrastEnforced: false,
                ),
          child: Scaffold(
            extendBodyBehindAppBar: false,
            backgroundColor: pageBg(context),
            appBar: AppBar(
              flexibleSpace: const FrostedAppBarBackground(),
              forceMaterialTransparency: true,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              leading: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).maybePop(),
                child: Center(child: AppSvgIcon('back', color: mainText(context))),
              ),
              title: Text(appText('theme', context), style: TextStyle(color: mainText(context), fontSize: 21, fontWeight: FontWeight.w700)),
            ),
            body: FrostedAppBarBody(
            toolbarHeight: 56,
            bottomHeight: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: themeController.pureDark,
              builder: (context, pureBlack, _) => ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                child: ColoredBox(
                  color: softColor(context),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
                    children: [
                      Row(
                        children: [
                          Expanded(child: _ThemeChoiceCard(
                            mode: material_ui.ThemeMode.light,
                            selected: themeController.value == material_ui.ThemeMode.light,
                          )),
                          const SizedBox(width: 9),
                          Expanded(child: _ThemeChoiceCard(
                            mode: material_ui.ThemeMode.dark,
                            selected: themeController.value == material_ui.ThemeMode.dark && !pureBlack,
                          )),
                          const SizedBox(width: 9),
                          Expanded(child: _ThemeChoiceCard(
                            mode: material_ui.ThemeMode.system,
                            selected: themeController.value == material_ui.ThemeMode.system,
                          )),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                        decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(999)),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(appText('oled_black', context), style: TextStyle(color: mainText(context), fontWeight: FontWeight.w600, fontSize: 14)),
                            const SizedBox(height: 3),
                            Text(appText('oled_black_description', context), style: TextStyle(color: mutedText(context), fontSize: 12)),
                          ])),
                          const SizedBox(width: 12),
                          Opacity(
                            opacity: themeController.value == material_ui.ThemeMode.dark ? 1 : .45,
                            child: M3ExpressiveSwitch(
                              value: pureBlack,
                              onChanged: themeController.value == material_ui.ThemeMode.dark
                                  ? themeController.setPureDark
                                  : (_) {},
                            ),
                          ),
                        ]),
                      ),
                    ],
                  ),
                ),
              ),
            )
          ),
          ),
        );
      },
    );
  }
}

class _ThemeChoiceCard extends StatelessWidget {
  const _ThemeChoiceCard({required this.mode, required this.selected});
  final material_ui.ThemeMode mode;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final accent = accentColor(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => themeController.setMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: settingsCardColor(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? accent : lineColor(context).withOpacity(.55), width: selected ? 2 : .7),
        ),
        child: Stack(children: [
          _ThemePreview(mode: mode),
          if (selected)
            Positioned(
              right: 3,
              top: 3,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                child: const AppSvgIcon('check', size: 14, color: Colors.white),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.mode});
  final material_ui.ThemeMode mode;

  @override
  Widget build(BuildContext context) {
    const light = Color(0xFFF7F7F7);
    const dark = Color(0xFF1C1D1E);
    return ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: SizedBox(
        height: 104,
        width: double.infinity,
        child: mode == material_ui.ThemeMode.system
            ? Column(children: [
                Expanded(child: _PreviewHalf(background: light, foreground: const Color(0xFF444444))),
                Container(height: 1.5, color: const Color(0xFF858585)),
                Expanded(child: _PreviewHalf(background: dark, foreground: const Color(0xFFE8E8E8))),
              ])
            : _PreviewHalf(
                background: mode == material_ui.ThemeMode.light ? light : dark,
                foreground: mode == material_ui.ThemeMode.light ? const Color(0xFF444444) : const Color(0xFFE8E8E8),
              ),
      ),
    );
  }
}

class _PreviewHalf extends StatelessWidget {
  const _PreviewHalf({required this.background, required this.foreground});
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: background,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 13, height: 13, decoration: BoxDecoration(color: foreground.withOpacity(.16), shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Container(width: 28, height: 4, decoration: BoxDecoration(color: foreground.withOpacity(.65), borderRadius: BorderRadius.circular(8))),
              const Spacer(),
              AppSvgIcon('more', size: 13, color: foreground.withOpacity(.7)),
            ]),
            const SizedBox(height: 8),
            Container(height: 5, width: 55, decoration: BoxDecoration(color: foreground.withOpacity(.8), borderRadius: BorderRadius.circular(6))),
            const SizedBox(height: 5),
            Container(height: 4, width: 75, decoration: BoxDecoration(color: foreground.withOpacity(.28), borderRadius: BorderRadius.circular(6))),
            const Spacer(),
            Row(children: [
              for (var i = 0; i < 3; i++)
                Expanded(child: Container(height: 12, margin: EdgeInsets.only(right: i == 2 ? 0 : 4), decoration: BoxDecoration(color: foreground.withOpacity(.10), borderRadius: BorderRadius.circular(4)))),
            ]),
          ]),
        ),
      );
}