import 'package:flutter/material.dart';

import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/brand_icon.dart';
import '../../../shared/dialogs/app_dialog.dart';

String _searchBrandSlug(String name) {
  switch (name) {
    case 'DuckDuckGo':
      return 'duckduckgo';
    default:
      return name.toLowerCase().replaceAll(' ', '-');
  }
}

Future<void> showSearchEnginePicker(BuildContext context, {Rect? anchorRect}) async {
  final result = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: false,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(.40),
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 330),
      reverseDuration: Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (sheetContext) => BrowseItModalSheet(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Motor de pesquisa',
                  style: TextStyle(
                    color: mainText(sheetContext),
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            for (final engine in searchEngines)
              ListTile(
                minLeadingWidth: 32,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: BrandSvgIcon(
                  folder: 'search-engines',
                  name: _searchBrandSlug(engine.name),
                  size: 24,
                  fallback: 'search-engine',
                ),
                title: Text(
                  engine.name,
                  style: TextStyle(
                    color: mainText(sheetContext),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                trailing: activeSearchEngine.value.name == engine.name
                    ? AppSvgIcon('check', size: 22, color: accentColor(sheetContext))
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(engine.name),
              ),
          ],
        ),
      ),
    ),
  );

  if (result == null) return;
  for (final engine in searchEngines) {
    if (engine.name == result) {
      activeSearchEngine.select(engine);
      break;
    }
  }
}
