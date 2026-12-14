import 'package:flutter/material.dart';

import '../home_appearance_preferences.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: pageBg(context),
        appBar: AppBar(
          backgroundColor: pageBg(context),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text('Aparência', style: TextStyle(color: mainText(context), fontWeight: FontWeight.w700)),
          leading: GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: Center(child: AppSvgIcon('back', color: mainText(context), size: 24))),
        ),
        body: ListView(padding: const EdgeInsets.all(17), children: [
          Text('Personalização do início', style: TextStyle(color: mainText(context), fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ValueListenableBuilder<bool>(
            valueListenable: homeSitesVisible,
            builder: (context, visible, _) => GestureDetector(
              onTap: () => setHomeSitesVisible(!visible),
              child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(17)),
                child: Row(children: [
                  Container(width: 42, height: 42, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(13)), child: Center(child: AppSvgIcon('global', size: 22, color: mainText(context)))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Mostrar secção de sites', style: TextStyle(color: mainText(context), fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('Oculta ou mostra os atalhos de sites apenas na página principal.', style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.35)),
                  ])),
                  const SizedBox(width: 10),
                  _CustomSwitch(value: visible),
                ]),
              ),
            ),
          ),
        ]),
      );
}

class _CustomSwitch extends StatelessWidget {
  const _CustomSwitch({required this.value});
  final bool value;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 46,
        height: 27,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: value ? accentColor(context) : mutedText(context).withOpacity(.28), borderRadius: BorderRadius.circular(30)),
        child: AnimatedAlign(duration: const Duration(milliseconds: 180), alignment: value ? Alignment.centerRight : Alignment.centerLeft, child: Container(width: 21, height: 21, decoration: BoxDecoration(color: value ? Colors.black : mainText(context), shape: BoxShape.circle))),
      );
}
