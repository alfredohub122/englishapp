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
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final size = overlay?.size ?? MediaQuery.sizeOf(context);
  final anchor = anchorRect ?? Rect.fromLTWH(14, MediaQuery.paddingOf(context).top + 54, 38, 38);
  final result = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      anchor.left,
      anchor.bottom + 7,
      size.width - anchor.right,
      size.height - anchor.bottom - 7,
    ),
    constraints: const BoxConstraints(minWidth: 218, maxWidth: 282),
    color: settingsCardColor(context),
    elevation: 8,
    items: <PopupMenuEntry<String>>[
      PopupMenuItem<String>(
        value: '__ai_search__',
        height: 48,
        child: Row(children: [
          const BrandSvgIcon(folder: 'search-engines', name: 'ai-search', size: 23, fallback: 'ai-models'),
          const SizedBox(width: 12),
          const Expanded(child: Text('AI Search')),
          if (aiSearchModeEnabled.value) AppSvgIcon('check', size: 18, color: accentColor(context)),
        ]),
      ),
      const PopupMenuDivider(height: 8),
      for (final engine in searchEngines)
        PopupMenuItem<String>(
          value: engine.name,
          height: 46,
          child: Row(children: [
            BrandSvgIcon(folder: 'search-engines', name: _searchBrandSlug(engine.name), size: 22, fallback: 'search-engine'),
            const SizedBox(width: 12),
            Expanded(child: Text(engine.name)),
            if (!aiSearchModeEnabled.value && activeSearchEngine.value.name == engine.name)
              AppSvgIcon('check', size: 18, color: accentColor(context)),
          ]),
        ),
    ],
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
