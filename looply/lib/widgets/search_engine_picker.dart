import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import 'app_svg_icon.dart';
import 'brand_svg_icon.dart';

String _searchBrandSlug(String name) {
  switch (name) {
    case 'AI Search': return 'ai-search';
    case 'DuckDuckGo': return 'duckduckgo';
    default: return name.toLowerCase().replaceAll(' ', '-');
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
    ),
    builder: (sheetContext) => Material(
      color: settingsCardColor(sheetContext),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.45), borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(7, 2, 7, 8),
              child: Align(alignment: Alignment.centerLeft, child: Text('Motor de pesquisa', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: const BrandSvgIcon(folder: 'search-engines', name: 'ai-search', size: 23, fallback: 'ai-models'),
              title: const Text('AI Search'),
              trailing: aiSearchModeEnabled.value ? AppSvgIcon('check', size: 18, color: accentColor(sheetContext)) : null,
              onTap: () => Navigator.of(sheetContext).pop('__ai_search__'),
            ),
            const Divider(height: 8),
            for (final engine in searchEngines)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: BrandSvgIcon(folder: 'search-engines', name: _searchBrandSlug(engine.name), size: 22, fallback: 'search-engine'),
                title: Text(engine.name),
                trailing: !aiSearchModeEnabled.value && activeSearchEngine.value.name == engine.name
                    ? AppSvgIcon('check', size: 18, color: accentColor(sheetContext))
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(engine.name),
              ),
          ]),
        ),
      ),
    ),
  );

  if (result == null) return;
  if (result == '__ai_search__') {
    aiSearchModeEnabled.value = true;
    return;
  }
  for (final engine in searchEngines) {
    if (engine.name == result) {
      activeSearchEngine.select(engine);
      aiSearchModeEnabled.value = false;
      break;
    }
  }
}
