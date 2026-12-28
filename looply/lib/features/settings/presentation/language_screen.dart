import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart' show M3ERadio, M3ERadioGroup;

import '../../../core/localization/app_localization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../shared/widgets/material_symbols.dart';

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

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
        leading: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: AppBackButton(
            tooltip: appText('back', context),
            color: text,
          ),
        ),
        title: Text(appText('select_language', context)),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      body: FrostedAppBarBody(
            toolbarHeight: 56,
            bottomHeight: 0,
            child: ValueListenableBuilder<AppLanguage>(
        valueListenable: appLanguageController,
        builder: (context, selected, _) => ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
          children: [
            // M3ERadioGroup gerencia o estado de seleção do grupo inteiro
            // (groupValue/onChanged). O card e os divisores agora são
            // manuais (Container + Column), no mesmo padrão usado em
            // profile_screen.dart e settings_screen.dart, cortando de
            // ponta a ponta em vez de depender do M3ESegmentedColumn.
            M3ERadioGroup<String>(
              groupValue: selected.code,
              groupLabel: appText('select_language', context),
              onChanged: (code) {
                if (code == null) return;
                final language = supportedAppLanguages.firstWhere((lang) => lang.code == code);
                appLanguageController.select(language);
                Navigator.of(context).maybePop();
              },
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: settingsCardColor(context),
                  borderRadius: BorderRadius.circular(22),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < supportedAppLanguages.length; i++) ...[
                      if (i > 0) Container(height: 3, color: pageBg(context)),
                      _LanguageRow(
                        language: supportedAppLanguages[i],
                        selectedCode: selected.code,
                        onTap: () {
                          appLanguageController.select(supportedAppLanguages[i]);
                          Navigator.of(context).maybePop();
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      )
          ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({required this.language, required this.selectedCode, required this.onTap});
  final AppLanguage language;
  final String selectedCode;
  final VoidCallback onTap;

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
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: pillColor(context), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: AppMaterialIcon(AppIcons.globe, color: text, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(language.nativeName, style: TextStyle(color: text, fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 2),
                    Text(language.name, style: TextStyle(color: muted, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              M3ERadio<String>(
                value: language.code,
                groupValue: selectedCode,
                onChanged: (code) {
                  if (code == null) return;
                  onTap();
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }
}