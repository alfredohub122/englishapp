import 'dart:ui' show Rect;

import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localization.dart';
import '../../../core/models/app_models.dart';
import '../../../app/shell/shell_tab_request.dart';
import '../../../core/theme/app_theme.dart';

/// Miniaturas de separadores recentes. A origem da captura é passada à shell
/// para reutilizar o Container Transform já usado pela grelha de separadores.
class RecentTabPreviewsCard extends StatefulWidget {
  const RecentTabPreviewsCard({
    super.key,
    required this.previewKeys,
    this.compact = false,
    this.height,
  });

  final Map<String, GlobalKey> previewKeys;
  final bool compact;
  final double? height;

  @override
  State<RecentTabPreviewsCard> createState() => _RecentTabPreviewsCardState();
}

class _RecentTabPreviewsCardState extends State<RecentTabPreviewsCard> {
  Rect? _rectFor(String id) {
    try {
      final box = widget.previewKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      final origin = box.localToGlobal(Offset.zero);
      return origin & box.size;
    } catch (_) {
      return null;
    }
  }

  void _open(BrowserTab tab) {
    final image = tab.thumbnail;
    if (image == null || image.isEmpty) return;
    tabsController.activate(tab.id);
    ShellTabRequest.instance.requestBrowserFromPreview(
      tabId: tab.id,
      screenshot: image,
      sourceRect: _rectFor(tab.id),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: tabsController,
        builder: (context, _) {
          final visible = tabsController.tabs
              .where((tab) =>
                  tab.kind != TabKind.appScreen &&
                  !tab.isIncognito &&
                  tab.thumbnail != null &&
                  tab.thumbnail!.isNotEmpty)
              .toList()
            ..sort((a, b) => b.lastActivity.compareTo(a.lastActivity));
          final tabs = visible.take(10).toList(growable: false);
          widget.previewKeys.removeWhere((id, _) => !tabs.any((tab) => tab.id == id));

          final titleHeight = widget.compact ? 0.0 : 30.0;
          final outerPadding = widget.compact ? 9.0 : 13.0;
          final previewHeight = widget.height == null
              ? (widget.compact ? 108.0 : 122.0)
              : (widget.height! - titleHeight - outerPadding * 2)
                  .clamp(72.0, 360.0)
                  .toDouble();

          return SizedBox(
            height: widget.height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (!widget.compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(5, 1, 5, 9),
                    child: Text(
                      appText('recent', context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: mainText(context),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Container(
                  padding: EdgeInsets.all(outerPadding),
                  decoration: BoxDecoration(
                    color: settingsCardColor(context),
                    borderRadius: BorderRadius.circular(widget.compact ? 23 : 29),
                  ),
                  child: SizedBox(
                    height: previewHeight,
                    child: tabs.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                appText('no_tabs', context),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: mutedText(context), fontSize: 11.5),
                              ),
                            ),
                          )
                        : ListView.separated(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            itemCount: tabs.length,
                            separatorBuilder: (_, __) => SizedBox(width: widget.compact ? 8 : 11),
                            itemBuilder: (context, index) {
                              final tab = tabs[index];
                              final key = widget.previewKeys.putIfAbsent(tab.id, GlobalKey.new);
                              return GestureDetector(
                                key: key,
                                onTap: () => _open(tab),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(widget.compact ? 11 : 13),
                                  child: SizedBox(
                                    width: widget.compact ? 78 : 92,
                                    child: Image.memory(
                                      tab.thumbnail!,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      filterQuality: FilterQuality.medium,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}
