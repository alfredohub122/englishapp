import 'package:flutter/material.dart';
import 'package:material_ui/material_ui.dart' as material_ui show ThemeMode;
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pageBg(context),
      appBar: AppBar(
        backgroundColor: pageBg(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: AppSvgIcon('back', color: mainText(context))),
        title: Text('Tema', style: TextStyle(color: mainText(context), fontSize: 21, fontWeight: FontWeight.w700)),
      ),
      body: AnimatedBuilder(
        animation: themeController,
        builder: (context, _) => ValueListenableBuilder<bool>(
          valueListenable: themeController.pureDark,
          builder: (context, pureBlack, _) => ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
            children: [
              Text('Escolhe a aparência do BrowseIt', style: TextStyle(color: mutedText(context), fontSize: 13)),
              const SizedBox(height: 18),
              _ThemeChoiceCard(mode: material_ui.ThemeMode.light, selected: themeController.value == material_ui.ThemeMode.light, title: 'Claro'),
              const SizedBox(height: 14),
              _ThemeChoiceCard(mode: material_ui.ThemeMode.dark, selected: themeController.value == material_ui.ThemeMode.dark && !pureBlack, title: 'Escuro'),
              const SizedBox(height: 14),
              _ThemeChoiceCard(mode: material_ui.ThemeMode.system, selected: themeController.value == material_ui.ThemeMode.system, title: 'Automático'),
              const SizedBox(height: 14),
              Material(color: settingsCardColor(context), borderRadius: BorderRadius.circular(20), child: SwitchListTile.adaptive(
                value: pureBlack,
                onChanged: themeController.value == material_ui.ThemeMode.dark ? themeController.setPureDark : null,
                title: Text('Preto AMOLED', style: TextStyle(color: mainText(context), fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text('Fundo preto para ecrãs OLED', style: TextStyle(color: mutedText(context), fontSize: 12)),
                activeColor: accentColor(context),
              )),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeChoiceCard extends StatelessWidget {
  const _ThemeChoiceCard({required this.mode, required this.selected, required this.title});
  final material_ui.ThemeMode mode;
  final bool selected;
  final String title;

  @override
  Widget build(BuildContext context) {
    final accent = accentColor(context);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => themeController.setMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: settingsCardColor(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? accent : lineColor(context), width: selected ? 1.8 : .7),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _ThemePreview(mode: mode),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text(title, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w700))),
            if (selected) Icon(Icons.check_circle_rounded, color: accent, size: 21),
          ]),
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
    final light = const Color(0xFFF7F7F7);
    final dark = const Color(0xFF1C1D1E);
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: SizedBox(height: 112, width: double.infinity, child: mode == material_ui.ThemeMode.system
          ? Column(children: [Expanded(child: _PreviewHalf(background: light, foreground: const Color(0xFF444444))), Container(height: 1.5, color: const Color(0xFF858585)), Expanded(child: _PreviewHalf(background: dark, foreground: const Color(0xFFE8E8E8)))])
          : _PreviewHalf(background: mode == material_ui.ThemeMode.light ? light : dark, foreground: mode == material_ui.ThemeMode.light ? const Color(0xFF444444) : const Color(0xFFE8E8E8))),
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
    child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Container(width: 19, height: 19, decoration: BoxDecoration(color: foreground.withOpacity(.16), shape: BoxShape.circle)), const SizedBox(width: 8), Container(width: 70, height: 6, decoration: BoxDecoration(color: foreground.withOpacity(.65), borderRadius: BorderRadius.circular(8))), const Spacer(), Icon(Icons.more_horiz_rounded, size: 17, color: foreground.withOpacity(.7))]),
      const SizedBox(height: 10),
      Container(height: 7, width: 160, decoration: BoxDecoration(color: foreground.withOpacity(.8), borderRadius: BorderRadius.circular(6))),
      const SizedBox(height: 6),
      Container(height: 5, width: 225, decoration: BoxDecoration(color: foreground.withOpacity(.28), borderRadius: BorderRadius.circular(6))),
      const Spacer(),
      Row(children: [for (var i=0;i<3;i++) Expanded(child: Container(height: 18, margin: EdgeInsets.only(right: i==2 ? 0 : 7), decoration: BoxDecoration(color: foreground.withOpacity(.10), borderRadius: BorderRadius.circular(5))))]),
    ])),
  );
}
