part of '../rich_text_renderer.dart';

class _RichTextBlockParser {
  static List<Widget> parse(String raw, BrowseRichTextPalette s, {TextStyle? bodyTextStyle}) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final mathExtract = _extractMathBlocks(normalized);
    if (mathExtract.blocks.isEmpty) {
      return _parseStructural(normalized, s, bodyTextStyle: bodyTextStyle);
    }

    final markerRe = RegExp(r'\u0000MB(\d+)\u0000');
    final widgets = <Widget>[];
    int last = 0;
    for (final m in markerRe.allMatches(mathExtract.textWithMarkers)) {
      if (m.start > last) {
        final segment = mathExtract.textWithMarkers.substring(last, m.start);
        if (segment.trim().isNotEmpty) {
          widgets.addAll(_parseStructural(segment, s, bodyTextStyle: bodyTextStyle));
        }
      }
      final idx = int.parse(m.group(1)!);
      if (idx < mathExtract.blocks.length) {
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: MathInline(expression: mathExtract.blocks[idx], s: s, block: true),
        ));
      }
      last = m.end;
    }
    if (last < mathExtract.textWithMarkers.length) {
      final segment = mathExtract.textWithMarkers.substring(last);
      if (segment.trim().isNotEmpty) {
        widgets.addAll(_parseStructural(segment, s, bodyTextStyle: bodyTextStyle));
      }
    }
    return widgets;
  }

  static List<Widget> _parseStructural(String raw, BrowseRichTextPalette s, {TextStyle? bodyTextStyle}) {
    final lines = raw.split('\n');
    final widgets = <Widget>[];
    int i = 0;
    List<List<String>>? tableRows;
    List<TextAlign>? tableAlignments;

    void flushTable() {
      if (tableRows != null && tableRows!.isNotEmpty) {
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Container(
            color: s.pageBackground,
            child: _AiTable(
              rows: tableRows!,
              s: s,
              alignments: tableAlignments,
            ),
          ),
        ));
      }
      tableRows = null;
      tableAlignments = null;
    }

    bool isFence(String value) => RegExp(r'^\s*(```+|~~~+)').hasMatch(value);

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        flushTable();
        if (widgets.isNotEmpty && widgets.last is! SizedBox) {
          widgets.add(const SizedBox(height: 5));
        }
        i++;
        continue;
      }

      if (RegExp(r'^<details>\s*$').hasMatch(trimmed) ||
          trimmed.startsWith('<details>')) {
        flushTable();
        final detailLines = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('</details>')) {
          detailLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        widgets.add(_buildDetailsBlock(detailLines.join('\n'), s, bodyTextStyle: bodyTextStyle));
        continue;
      }

      final headerMatch = RegExp(r'^\s*(#{1,6})\s+(.*?)(?:\s+#+)?$').firstMatch(line);
      if (headerMatch != null) {
        flushTable();
        final level = headerMatch.group(1)!.length;
        final content = headerMatch.group(2)!.trim();
        widgets.add(Padding(
          padding: EdgeInsets.only(
            top: widgets.isEmpty ? 0 : (level <= 2 ? 13 : 9),
            bottom: level <= 2 ? 7 : 5,
          ),
          child: _formattedText(
            content,
            s,
            fontSize: switch (level) {
              1 => 25,
              2 => 22,
              3 => 20,
              4 => 18.5,
              5 => 17.5,
              _ => 17,
            },
            fontWeight: FontWeight.w700,
            bodyTextStyle: bodyTextStyle,
          ),
        ));
        i++;
        continue;
      }

      if (i + 1 < lines.length && trimmed.isNotEmpty) {
        final next = lines[i + 1].trim();
        final isH1 = RegExp(r'^={3,}$').hasMatch(next);
        final isH2 = RegExp(r'^-{3,}$').hasMatch(next);
        if ((isH1 || isH2) &&
            !trimmed.startsWith('-') &&
            !trimmed.startsWith('*') &&
            !trimmed.startsWith('+') &&
            !trimmed.startsWith('>')) {
          flushTable();
          widgets.add(Padding(
            padding: EdgeInsets.only(top: widgets.isEmpty ? 0 : 12, bottom: 6),
            child: _formattedText(
              trimmed,
              s,
              fontSize: isH1 ? 24 : 20,
              fontWeight: FontWeight.w700,
              bodyTextStyle: bodyTextStyle,
            ),
          ));
          i += 2;
          continue;
        }
      }

      if (RegExp(r'^\s*([-*_])(?:\s*\1){2,}\s*$').hasMatch(line)) {
        flushTable();
        widgets.add(const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Divider(height: 1, thickness: 1),
        ));
        i++;
        continue;
      }

      final tableCandidate = _splitTableRow(trimmed);
      final isLastLine = i == lines.length - 1;
      if (tableCandidate != null) {
        final nextRow = i + 1 < lines.length ? _splitTableRow(lines[i + 1].trim()) : null;
        final looksLikeHeader = nextRow != null && _isTableSeparatorRow(nextRow);
        if (looksLikeHeader || tableRows != null) {
          final rowIncomplete = isLastLine && !trimmed.endsWith('|');
          if (rowIncomplete) {
            i++;
            continue;
          }
          if (looksLikeHeader) {
            tableRows ??= [];
            tableRows!.add(tableCandidate);
            tableAlignments = _parseTableAlignments(nextRow!);
            i += 2;
          } else if (!_isTableSeparatorRow(tableCandidate)) {
            tableRows ??= [];
            tableRows!.add(tableCandidate);
            i++;
          } else {
            i++;
          }
          continue;
        }
      }
      if (tableRows != null) flushTable();

      if (isFence(trimmed)) {
        final fence = RegExp(r'^(```+|~~~+)').firstMatch(trimmed)!;
        final marker = fence.group(1)!;
        final info = trimmed.substring(fence.end).trim();
        final codeLines = <String>[];
        i++;
        while (i < lines.length) {
          final candidate = lines[i].trimLeft();
          if (candidate.startsWith(marker)) break;
          codeLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: AiCodeBlock(
            code: codeLines.join('\n'),
            language: info.isEmpty ? 'text' : info.split(RegExp(r'\s+')).first,
            s: s,
          ),
        ));
        continue;
      }

      if (RegExp(r'^(?: {4}|\t)').hasMatch(line)) {
        final codeLines = <String>[];
        while (i < lines.length) {
          final current = lines[i];
          if (current.trim().isEmpty) {
            codeLines.add('');
            i++;
            continue;
          }
          if (!RegExp(r'^(?: {4}|\t)').hasMatch(current)) break;
          codeLines.add(current.startsWith('\t')
              ? current.substring(1)
              : current.substring(current.length >= 4 ? 4 : current.length));
          i++;
        }
        while (codeLines.isNotEmpty && codeLines.last.isEmpty) {
          codeLines.removeLast();
        }
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: AiCodeBlock(code: codeLines.join('\n'), language: 'text', s: s),
        ));
        continue;
      }

      if (trimmed.startsWith('>')) {
        final quoteLines = <String>[];
        String? admonitionType;
        bool firstLine = true;

        while (i < lines.length) {
          final currentTrimmed = lines[i].trim();
          if (!currentTrimmed.startsWith('>')) break;

          var content = currentTrimmed.replaceFirst(RegExp(r'^>\s?'), '');
          if (firstLine) {
            final tagMatch = RegExp(
              r'^\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION|INFO|SUCCESS|QUESTION)\]\s*',
              caseSensitive: false,
            ).firstMatch(content);
            if (tagMatch != null) {
              admonitionType = tagMatch.group(1)!.toUpperCase();
              content = content.substring(tagMatch.end);
            }
            firstLine = false;
          }
          quoteLines.add(content);
          i++;
        }

        final quoteText = quoteLines.join('\n').trim();
        final label = admonitionType == null ? null : _admonitionLabel(admonitionType!);
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 3,
                  margin: const EdgeInsets.only(right: 11),
                  decoration: BoxDecoration(
                    color: s.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (label != null) ...[
                        Text(
                          label,
                          style: (bodyTextStyle ?? const TextStyle()).copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: s.onSurface,
                            letterSpacing: 0.1,
                          ),
                        ),
                        const SizedBox(height: 5),
                      ],
                      _formattedText(quoteText, s, bodyTextStyle: bodyTextStyle),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ));
        continue;
      }

      final listMatch = RegExp(
        r'^(\s*)([-+*]|\d+[.)]|[a-zA-Z][.)])\s+(?:\[([ xX])\]\s+)?(.*)$',
      ).firstMatch(line);
      if (listMatch != null) {
        flushTable();
        final rendered = <Widget>[];

        while (i < lines.length) {
          final current = lines[i];
          final match = RegExp(
            r'^(\s*)([-+*]|\d+[.)]|[a-zA-Z][.)])\s+(?:\[([ xX])\]\s+)?(.*)$',
          ).firstMatch(current);
          if (match == null) break;

          final indent = match.group(1)!.replaceAll('\t', '    ').length;
          final marker = match.group(2)!;
          final checked = match.group(3);
          final content = match.group(4)!;
          final left = (indent ~/ 2) * 18.0;
          final isOrdered = RegExp(r'^(?:\d+[.)]|[a-zA-Z][.)])$').hasMatch(marker);
          final markerText = isOrdered ? marker : null;

          rendered.add(Padding(
            padding: EdgeInsets.only(left: left, bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 26,
                  child: checked != null
                      ? Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: _RichMaterialIcon(
                            checked.toLowerCase() == 'x'
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: 17,
                            color: checked.toLowerCase() == 'x'
                                ? s.primary
                                : s.onSurfaceVariant,
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: markerText == null
                              ? Container(
                                  width: 5.5,
                                  height: 5.5,
                                  margin: const EdgeInsets.only(top: 8, left: 4),
                                  decoration: BoxDecoration(
                                    color: s.onSurfaceVariant,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : Text(
                                  markerText,
                                  style: (bodyTextStyle ?? const TextStyle()).copyWith(
                                    fontSize: 15.5,
                                    color: s.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                ),
                Expanded(
                  child: _formattedText(
                    content,
                    s,
                    fontWeight: checked?.toLowerCase() == 'x' ? FontWeight.normal : null,
                    bodyTextStyle: bodyTextStyle,
                  ),
                ),
              ],
            ),
          ));
          i++;
        }

        widgets.addAll(rendered);
        continue;
      }

      if (i + 1 < lines.length && trimmed.isNotEmpty && lines[i + 1].trimLeft().startsWith(':')) {
        flushTable();
        final term = trimmed;
        i++;
        final defs = <String>[];
        while (i < lines.length && lines[i].trimLeft().startsWith(':')) {
          defs.add(lines[i].trimLeft().substring(1).trim());
          i++;
        }
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _formattedText(term, s, fontWeight: FontWeight.w700, bodyTextStyle: bodyTextStyle),
              for (final def in defs)
                Padding(
                  padding: const EdgeInsets.only(left: 18, top: 2),
                  child: _formattedText(def, s, bodyTextStyle: bodyTextStyle),
                ),
            ],
          ),
        ));
        continue;
      }

      final hardBreak = RegExp(r'(?: {2,}|\\)$').hasMatch(line);
      final content = hardBreak
          ? line.replaceFirst(RegExp(r'(?: {2,}|\\)$'), '')
          : trimmed;
      widgets.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: _formattedText(content, s, forceLineBreak: hardBreak, bodyTextStyle: bodyTextStyle),
      ));
      i++;
    }

    flushTable();
    return widgets;
  }

  static Widget _buildDetailsBlock(String content, BrowseRichTextPalette s, {TextStyle? bodyTextStyle}) {
    String summary = 'Detalhes';
    var body = content;
    final summaryMatch = RegExp(r'<summary>(.*?)</summary>', dotAll: true).firstMatch(content);
    if (summaryMatch != null) {
      summary = summaryMatch.group(1)!.trim();
      body = content.replaceRange(summaryMatch.start, summaryMatch.end, '').trim();
    }
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: ExpansionTile(
        title: Text(summary, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: s.onSurface)),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        iconColor: s.onSurfaceVariant,
        collapsedIconColor: s.onSurfaceVariant,
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: _formattedText(body, s, bodyTextStyle: bodyTextStyle),
          ),
        ],
      ),
    );
  }

  static List<String>? _splitTableRow(String line) {
    if (!line.contains('|')) return null;
    final value = line.trim();
    if (!(value.startsWith('|') || value.endsWith('|'))) return null;

    var body = value;
    if (body.startsWith('|')) body = body.substring(1);
    if (body.endsWith('|')) body = body.substring(0, body.length - 1);

    final cells = <String>[];
    final current = StringBuffer();
    bool escaped = false;
    for (final char in body.split('')) {
      if (escaped) {
        current.write(char);
        escaped = false;
      } else if (char == '\\') {
        escaped = true;
      } else if (char == '|') {
        cells.add(current.toString().trim());
        current.clear();
      } else {
        current.write(char);
      }
    }
    if (escaped) current.write('\\');
    cells.add(current.toString().trim());
    return cells;
  }

  static bool _isTableSeparatorRow(List<String> row) {
    if (row.isEmpty) return false;
    return row.every((cell) => RegExp(r'^:?-{3,}:?$').hasMatch(cell.trim()));
  }

  static List<TextAlign>? _parseTableAlignments(List<String> separatorRow) {
    final alignments = <TextAlign>[];
    for (final cell in separatorRow) {
      final t = cell.trim();
      if (t.startsWith(':') && t.endsWith(':')) {
        alignments.add(TextAlign.center);
      } else if (t.endsWith(':')) {
        alignments.add(TextAlign.right);
      } else {
        alignments.add(TextAlign.left);
      }
    }
    return alignments;
  }

  static String _admonitionLabel(String type) => switch (type) {
        'NOTE' => 'Nota',
        'TIP' => 'Dica',
        'IMPORTANT' => 'Importante',
        'WARNING' => 'Aviso',
        'CAUTION' => 'Cuidado',
        'INFO' => 'Informação',
        'SUCCESS' => 'Sucesso',
        'QUESTION' => 'Questão',
        _ => 'Nota',
      };

  // Cor fixa do código inline (azul fixo, não ligado ao tema).
  static const Color _kInlineCodeColor = Color(0xFF5B9DF0);

  static List<InlineSpan> inlineSpans(
    String raw,
    BrowseRichTextPalette s, {
    double fontSize = 15.5,
    bool forceLineBreak = false,
  }) {
    final processed = _normalizeInlineMarkdown(raw);
    final spans = <InlineSpan>[];

    final pattern = RegExp(
      r'(\$\$[^$\n]+?\$\$)|'
      r'(\$[^$\n]+?\$)|'
      r'(!?\[[^\]\n]+\]\([^\)\n]+(?:\s+[\x22\x27][^\x22\x27]*[\x22\x27])?\))|'
      r'(\*\*\*[^*\n]+?\*\*\*)|'
      r'(\*\*[^*\n]+?\*\*|__[^_\n]+?__)|'
      r'(~~[^~\n]+?~~)|'
      r'(\*(?!\*)(?!\s)[^*\n]+?(?<!\s)(?<!\*)\*(?!\*)|_(?!\s)[^_\n]+?(?<!\s)_)|'
      r'(==[^=\n]+?==)|'
      r'(\+\+[^+\n]+?\+\+)|'
      r'(<sup>[^<]+</sup>)|'
      r'(<sub>[^<]+</sub>)|'
      r'(```[^`\n]*```)|'
      r'(`[^`\n]+?`)|'
      r'(\^\([^\)\n]+\)|\^\w+)|'
      r'(\~\([^\)\n]+\)|\~\w+)|'
      r'(https?://[^\s<>]+)|'
      r'(?<=\s|^)([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})(?=\s|$)|'
      r'(<br\s*/?>)|'
      r'(\\)$',
      multiLine: true,
    );

    int last = 0;
    for (final m in pattern.allMatches(processed)) {
      if (m.start > last) {
        spans.add(TextSpan(text: _unescapeInline(processed.substring(last, m.start))));
      }

      final token = m.group(0)!;
      if (token.startsWith('\$\$') && token.endsWith('\$\$')) {
        final expr = token.substring(2, token.length - 2);
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: MathInline(expression: expr, s: s, block: false),
        ));
      } else if (token.startsWith(r'$')) {
        final expr = token.substring(1, token.length - 1);
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: MathInline(expression: expr, s: s, block: false),
        ));
      } else if (token.startsWith('![')) {
        final match = RegExp(r'^!\[([^\]]*)\]\(([^)]+)\)').firstMatch(token);
        if (match != null) {
          final alt = match.group(1)!.trim();
          final imageUrl = _richSafeUrl(match.group(2));
          if (imageUrl.isNotEmpty) {
            spans.add(WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    imageUrl,
                    width: 260,
                    height: 150,
                    fit: BoxFit.cover,
                    semanticLabel: alt.isEmpty ? 'Imagem da resposta' : alt,
                    loadingBuilder: (context, child, progress) => progress == null
                        ? child
                        : Container(width: 260, height: 150, color: s.hover, alignment: Alignment.center,
                            child: SizedBox(width: 20, height: 20, child: BrowseItLoader(size: 20, strokeWidth: 2, color: s.primary))),
                    errorBuilder: (_, __, ___) => Container(
                      width: 260,
                      height: 76,
                      color: s.hover,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(10),
                      child: Text(alt.isEmpty ? 'Imagem indisponível' : alt,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: s.onSurfaceVariant, fontSize: 11.5)),
                    ),
                  ),
                ),
              ),
            ));
          } else {
            spans.add(TextSpan(text: alt.isEmpty ? 'imagem indisponível' : alt));
          }
        }
      } else if (token.startsWith('[')) {
        final match = RegExp(r'^\[([^\]]+)\]\(([^)]+)\)').firstMatch(token);
        if (match != null) {
          final label = match.group(1)!;
          final url = match.group(2)!;
          spans.add(TextSpan(
            text: label,
            style: const TextStyle(decoration: TextDecoration.underline),
            recognizer: null,
            semanticsLabel: '$label — $url',
          ));
        }
      } else if (token.startsWith('***')) {
        spans.add(TextSpan(
          text: token.substring(3, token.length - 3),
          style: const TextStyle(fontWeight: FontWeight.w700, fontStyle: FontStyle.italic),
        ));
      } else if (token.startsWith('**') || token.startsWith('__')) {
        spans.add(TextSpan(
          text: _unescapeInline(token.substring(2, token.length - 2)),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ));
      } else if (token.startsWith('~~')) {
        spans.add(TextSpan(
          text: _unescapeInline(token.substring(2, token.length - 2)),
          style: const TextStyle(decoration: TextDecoration.lineThrough),
        ));
      } else if (token.startsWith('==')) {
        final value = token.substring(2, token.length - 2);
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
            decoration: BoxDecoration(
              color: s.primary.withOpacity(0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: fontSize,
                color: s.primary,
                fontWeight: FontWeight.w600,
                height: 1.0,
              ),
            ),
          ),
        ));
      } else if (token.startsWith('++')) {
        spans.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: const TextStyle(decoration: TextDecoration.underline),
        ));
      } else if (token.startsWith('<sup>')) {
        final value = token.substring(5, token.length - 6);
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.top,
          child: Transform.translate(
            offset: Offset(0, -fontSize * 0.35),
            child: Text(value, style: TextStyle(fontSize: fontSize * 0.7, height: 1.0)),
          ),
        ));
      } else if (token.startsWith('<sub>')) {
        final value = token.substring(5, token.length - 6);
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          child: Transform.translate(
            offset: Offset(0, fontSize * 0.12),
            child: Text(value, style: TextStyle(fontSize: fontSize * 0.7, height: 1.0)),
          ),
        ));
      } else if (token.startsWith('```')) {
        spans.add(TextSpan(
          text: token.substring(3, token.length - 3),
          style: const TextStyle(fontFamily: 'monospace'),
        ));
      } else if (token.startsWith('`')) {
        // Código inline — fundo escuro, cantos arredondados (9px,
        // "curvado mas não pill"), borda FINA (0.6) s.outline, texto
        // AZUL FIXO #5B9DF0. WidgetSpan (não TextSpan.backgroundColor)
        // porque só um Container real dá cantos arredondados + borda.
        final value = _unescapeInline(token.substring(1, token.length - 1));
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: s.isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF0F0F0),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: s.outline, width: 0.6),
            ),
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: fontSize - 1,
                color: _kInlineCodeColor,
                height: 1.25,
              ),
            ),
          ),
        ));
      } else if (token.startsWith('^')) {
        final value = token.startsWith('^(')
            ? token.substring(2, token.length - 1)
            : token.substring(1);
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.top,
          child: Transform.translate(
            offset: Offset(0, -fontSize * 0.35),
            child: Text(value, style: TextStyle(fontSize: fontSize * 0.7, height: 1.0)),
          ),
        ));
      } else if (token.startsWith('~')) {
        final value = token.startsWith('~(')
            ? token.substring(2, token.length - 1)
            : token.substring(1);
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          child: Transform.translate(
            offset: Offset(0, fontSize * 0.12),
            child: Text(value, style: TextStyle(fontSize: fontSize * 0.7, height: 1.0)),
          ),
        ));
      } else if (token.startsWith('http://') || token.startsWith('https://')) {
        spans.add(TextSpan(
          text: token,
          style: const TextStyle(decoration: TextDecoration.underline),
          semanticsLabel: token,
        ));
      } else if (token.startsWith('<br')) {
        spans.add(const TextSpan(text: '\n'));
      } else if (token == r'\\') {
        spans.add(const TextSpan(text: '\n'));
      } else if (token.startsWith('*') || token.startsWith('_')) {
        spans.add(TextSpan(
          text: _unescapeInline(token.substring(1, token.length - 1)),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ));
      } else if (token.contains('@')) {
        spans.add(TextSpan(
          text: token,
          style: const TextStyle(decoration: TextDecoration.underline),
        ));
      }
      last = m.end;
    }

    if (last < processed.length) {
      spans.add(TextSpan(text: _unescapeInline(processed.substring(last))));
    }
    if (forceLineBreak) spans.add(const TextSpan(text: '\n'));
    return spans;
  }

  static String _normalizeInlineMarkdown(String value) {
    var result = value.replaceAll('\u200B', '');
    kEmojiShortcodes.forEach((code, replacement) {
      result = result.replaceAll(code, replacement);
    });
    return result;
  }

  static String _unescapeInline(String value) {
    return value.replaceAllMapped(RegExp(r'\\([\\`*_[\]{}()#+.!|>~-])'), (m) => m.group(1)!);
  }

  static Widget _formattedText(
    String raw,
    BrowseRichTextPalette s, {
    double fontSize = 15.5,
    FontWeight? fontWeight,
    bool forceLineBreak = false,
    TextStyle? bodyTextStyle,
  }) {
    final base = TextStyle(
      color: s.onSurface,
      fontSize: fontSize,
      fontWeight: fontWeight ?? FontWeight.normal,
      height: 1.45,
    );
    final merged = bodyTextStyle != null
        ? base.merge(bodyTextStyle).copyWith(
              fontSize: fontSize,
              fontWeight: fontWeight ?? bodyTextStyle.fontWeight ?? FontWeight.normal,
            )
        : base;

    return SelectableText.rich(
      TextSpan(
        style: merged,
        children: inlineSpans(
          raw,
          s,
          fontSize: fontSize,
          forceLineBreak: forceLineBreak,
        ),
      ),
    );
  }
}

class _AiTable extends StatelessWidget {
  final List<List<String>> rows;
  final BrowseRichTextPalette s;
  final List<TextAlign>? alignments;

  const _AiTable({
    required this.rows,
    required this.s,
    this.alignments,
  });

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final header = rows.first;
    final body = rows.length > 1 ? rows.sublist(1) : <List<String>>[];

    return ClipRRect(
      borderRadius: BorderRadius.zero,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          border: TableBorder.all(color: s.outline.withOpacity(0.4), width: 0.7),
          defaultColumnWidth: const IntrinsicColumnWidth(),
          children: [
            TableRow(
              decoration: BoxDecoration(color: s.hover),
              children: header
                  .asMap()
                  .entries
                  .map((e) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        child: Align(
                          alignment: _alignmentFor(e.key, alignments),
                          child: RichText(
                            text: TextSpan(
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: s.onSurface),
                              children: _RichTextBlockParser.inlineSpans(
                                  e.value, s, fontSize: 13.5),
                            ),
                          ),
                        ),
                      ))
                  .toList(),
            ),
            for (final row in body)
              TableRow(
                children: row
                    .asMap()
                    .entries
                    .map((e) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          child: Align(
                            alignment: _alignmentFor(e.key, alignments),
                            child: RichText(
                              text: TextSpan(
                                style: TextStyle(fontSize: 13.5, color: s.onSurface),
                                children: _RichTextBlockParser.inlineSpans(
                                    e.value, s, fontSize: 13.5),
                              ),
                            ),
                          ),
                        ))
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }

  Alignment _alignmentFor(int colIndex, List<TextAlign>? alignments) {
    if (alignments != null && colIndex < alignments.length) {
      switch (alignments[colIndex]) {
        case TextAlign.center: return Alignment.center;
        case TextAlign.right: return Alignment.centerRight;
        default: return Alignment.centerLeft;
      }
    }
    return Alignment.centerLeft;
  }
}

Widget buildAiTableFromWidgetJson(Map<String, dynamic> json, BrowseRichTextPalette s) {
  final headers = (json['headers'] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];
  final bodyRows = (json['rows'] as List?)
          ?.map((r) => (r as List).map((c) => c.toString()).toList())
          .toList() ??
      const <List<String>>[];
  if (headers.isEmpty && bodyRows.isEmpty) return const SizedBox.shrink();
  final allRows = <List<String>>[if (headers.isNotEmpty) headers, ...bodyRows];
  return Container(
    constraints: const BoxConstraints(maxWidth: 560),
    margin: const EdgeInsets.symmetric(vertical: 6),
    child: _AiTable(rows: allRows, s: s),
  );
}
