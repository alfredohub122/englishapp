part of '../rich_text_renderer.dart';

// ══════════════════════════════════════════════════════════════
// SYNTAX HIGHLIGHTING
// ══════════════════════════════════════════════════════════════

class _TokenPattern {
  final RegExp regex;
  final Color? color;
  final FontStyle? fontStyle;
  final FontWeight? fontWeight;

  const _TokenPattern(this.regex, {this.color, this.fontStyle, this.fontWeight});
}

class _CodeTokenColors {
  final Color background;
  final Color baseText;
  final Color tag;
  final Color attr;
  final Color string;
  final Color stringEscape;
  final Color comment;
  final Color doctype;
  final Color punct;
  final Color keyword;
  final Color keywordImport;
  final Color number;
  final Color function;
  final Color type;
  final Color constant;
  final Color operatorColor;
  final Color self;
  final Color decorator;
  final Color builtin;
  final Color property;

  const _CodeTokenColors({
    required this.background,
    required this.baseText,
    required this.tag,
    required this.attr,
    required this.string,
    required this.stringEscape,
    required this.comment,
    required this.doctype,
    required this.punct,
    required this.keyword,
    required this.keywordImport,
    required this.number,
    required this.function,
    required this.type,
    required this.constant,
    required this.operatorColor,
    required this.self,
    required this.decorator,
    required this.builtin,
    required this.property,
  });

  static const dark = _CodeTokenColors(
    background: Color(0xFF161616),
    baseText: Color(0xFFE8E8E8),
    tag: Color(0xFF79B8FF),
    attr: Color(0xFF9CDCFE),
    string: Color(0xFFE3B341),
    stringEscape: Color(0xFFFFD866),
    comment: Color(0xFF6A737D),
    doctype: Color(0xFF6CC7F5),
    punct: Color(0xFF9198A1),
    keyword: Color(0xFF79B8FF),
    keywordImport: Color(0xFFFF9E64),
    number: Color(0xFF79C0FF),
    function: Color(0xFF8AB4F8),
    type: Color(0xFFFFB454),
    constant: Color(0xFF56C7FF),
    operatorColor: Color(0xFF8AB4F8),
    self: Color(0xFFE06C75),
    decorator: Color(0xFF9ED072),
    builtin: Color(0xFF6FE3C4),
    property: Color(0xFF7EE7FC),
  );

  static const light = _CodeTokenColors(
    background: Color(0xFFF6F6F7),
    baseText: Color(0xFF1F2328),
    tag: Color(0xFF1A73E8),
    attr: Color(0xFF0B6FB0),
    string: Color(0xFF8A5A00),
    stringEscape: Color(0xFF9A6A00),
    comment: Color(0xFF6E7781),
    doctype: Color(0xFF0B6FB0),
    punct: Color(0xFF57606A),
    keyword: Color(0xFFCF222E),
    keywordImport: Color(0xFFB35900),
    number: Color(0xFF0550AE),
    function: Color(0xFF1A73E8),
    type: Color(0xFF9A5B00),
    constant: Color(0xFF0B6FB0),
    operatorColor: Color(0xFF1A73E8),
    self: Color(0xFFB3272D),
    decorator: Color(0xFF3F7D20),
    builtin: Color(0xFF116B5C),
    property: Color(0xFF0B6FB0),
  );

  static _CodeTokenColors of(bool isDark) => isDark ? dark : light;
}

class AiCodeBlock extends StatefulWidget {
  final String code;
  final String language;
  final BrowseRichTextPalette s;

  const AiCodeBlock({
    super.key,
    required this.code,
    required this.language,
    required this.s,
  });

  @override
  State<AiCodeBlock> createState() => _AiCodeBlockState();
}

class _AiCodeBlockState extends State<AiCodeBlock> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.code));
      if (!mounted) return;
      setState(() => _copied = true);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) setState(() => _copied = false);
      });
    } catch (_) {
      // A indisponibilidade temporária da área de transferência não deve
      // interromper a renderização da resposta.
    }
  }

  String get _displayLanguage {
    final lang = widget.language.toLowerCase().trim();
    const labels = {
      'dart': 'Dart',
      'js': 'JavaScript',
      'javascript': 'JavaScript',
      'jsx': 'JSX',
      'ts': 'TypeScript',
      'typescript': 'TypeScript',
      'tsx': 'TSX',
      'py': 'Python',
      'python': 'Python',
      'html': 'HTML',
      'htm': 'HTML',
      'xml': 'XML',
      'svg': 'SVG',
      'css': 'CSS',
      'scss': 'SCSS',
      'bash': 'Bash',
      'shell': 'Shell',
      'sh': 'Shell',
      'sql': 'SQL',
      'markdown': 'Markdown',
      'md': 'Markdown',
      'go': 'Go',
      'rust': 'Rust',
      'kotlin': 'Kotlin',
      'swift': 'Swift',
      'c': 'C',
      'cpp': 'C++',
      'c++': 'C++',
      'csharp': 'C#',
      'cs': 'C#',
      'java': 'Java',
      'json': 'JSON',
      'yaml': 'YAML',
      'yml': 'YAML',
      'toml': 'TOML',
      'ini': 'INI',
      'text': 'Texto',
    };
    return labels[lang] ?? (lang.isEmpty ? 'Texto' : lang);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = _CodeTokenColors.of(widget.s.isDark);
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 15.0,
      height: 1.7,
      color: tokens.baseText,
    );

    final codeSpans = _highlightCode(widget.code, widget.language, baseStyle, tokens);

    final appBarColor = Color.alphaBlend(
      (widget.s.isDark ? Colors.black : Colors.white).withOpacity(0.10),
      tokens.background,
    );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAppBar(appBarColor, tokens),
          _buildCodeBody(codeSpans, baseStyle),
        ],
      ),
    );
  }

  Widget _buildAppBar(Color appBarColor, _CodeTokenColors tokens) {
    final labelColor = tokens.comment;
    return Container(
      height: 40,
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(color: appBarColor),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _displayLanguage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: labelColor,
                letterSpacing: 0.2,
              ),
            ),
          ),
          _BareIconButton(
            svgAsset: _copied ? 'check.svg' : 'copy.svg',
            color: _copied ? const Color(0xFF4ADE80) : labelColor,
            hoverColor: tokens.baseText,
            onTap: _copy,
          ),
        ],
      ),
    );
  }

  Widget _buildCodeBody(List<TextSpan> spans, TextStyle baseStyle) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: SelectableText.rich(
        TextSpan(style: baseStyle, children: spans),
        textAlign: TextAlign.left,
      ),
    );
  }
}

class _BareIconButton extends StatefulWidget {
  final String svgAsset;
  final Color color;
  final Color hoverColor;
  final VoidCallback? onTap;

  const _BareIconButton({
    required this.svgAsset,
    required this.color,
    required this.hoverColor,
    this.onTap,
  });

  @override
  State<_BareIconButton> createState() => _BareIconButtonState();
}

class _BareIconButtonState extends State<_BareIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: _RichMaterialIcon(
              widget.svgAsset == 'check.svg' ? Icons.check_rounded : Icons.copy_rounded,
              size: 16,
              color: _hover ? widget.hoverColor : widget.color,
            ),
          ),
        ),
      ),
    );
  }
}

List<TextSpan> _highlightCode(String code, String language, TextStyle baseStyle, _CodeTokenColors tokens) {
  final lang = language.toLowerCase();

  if (lang == 'html' || lang == 'htm' || lang == 'xml' || lang == 'svg') {
    return _highlightHtml(code, baseStyle, tokens);
  }

  final patterns = _patternsForLanguage(lang, tokens);
  final lines = code.split('\n');
  final spans = <TextSpan>[];

  for (int i = 0; i < lines.length; i++) {
    if (i > 0) spans.add(TextSpan(text: '\n', style: baseStyle));
    spans.addAll(_highlightLineGeneric(lines[i], patterns, baseStyle));
  }

  return spans;
}

List<TextSpan> _highlightHtml(String code, TextStyle baseStyle, _CodeTokenColors tokens) {
  final styleBlockPattern = RegExp(r'<style[^>]*>([\s\S]*?)</style>', caseSensitive: false);
  if (styleBlockPattern.hasMatch(code)) {
    return _highlightHtmlWithCss(code, baseStyle, tokens);
  }

  final lines = code.split('\n');
  final spans = <TextSpan>[];

  for (int i = 0; i < lines.length; i++) {
    if (i > 0) spans.add(TextSpan(text: '\n', style: baseStyle));
    spans.addAll(_highlightHtmlLine(lines[i], baseStyle, tokens));
  }

  return spans;
}

List<TextSpan> _highlightHtmlWithCss(String code, TextStyle baseStyle, _CodeTokenColors tokens) {
  final spans = <TextSpan>[];
  int last = 0;
  final cssPattern = RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false);
  for (final m in cssPattern.allMatches(code)) {
    if (m.start > last) {
      spans.addAll(_highlightHtmlLine(code.substring(last, m.start), baseStyle, tokens));
    }
    final cssContent = code.substring(m.start, m.end);
    final cssInnerMatch = RegExp(r'<style[^>]*>([\s\S]*?)</style>', caseSensitive: false).firstMatch(cssContent);
    if (cssInnerMatch != null) {
      spans.add(TextSpan(
        text: '<style>',
        style: baseStyle.copyWith(color: tokens.tag, fontWeight: FontWeight.w600),
      ));
      final cssLines = cssInnerMatch.group(1)!.split('\n');
      for (final line in cssLines) {
        spans.addAll(_highlightLineGeneric(line, _patternsForLanguage('css', tokens), baseStyle));
        spans.add(TextSpan(text: '\n', style: baseStyle));
      }
      spans.add(TextSpan(
        text: '</style>',
        style: baseStyle.copyWith(color: tokens.tag, fontWeight: FontWeight.w600),
      ));
    } else {
      spans.add(TextSpan(text: cssContent, style: baseStyle));
    }
    last = m.end;
  }
  if (last < code.length) {
    spans.addAll(_highlightHtmlLine(code.substring(last), baseStyle, tokens));
  }
  return spans;
}

List<TextSpan> _highlightHtmlLine(String line, TextStyle baseStyle, _CodeTokenColors tokens) {
  final spans = <TextSpan>[];

  final commentMatch = RegExp(r'^(\s*)(<!--.*-->)(\s*)$').firstMatch(line);
  if (commentMatch != null) {
    spans.add(TextSpan(text: commentMatch.group(1), style: baseStyle));
    spans.add(TextSpan(
      text: commentMatch.group(2),
      style: baseStyle.copyWith(color: tokens.comment, fontStyle: FontStyle.italic),
    ));
    spans.add(TextSpan(text: commentMatch.group(3), style: baseStyle));
    return spans;
  }

  final doctypeMatch = RegExp(r'^(\s*)(<!DOCTYPE[^>]*>)(\s*)$', caseSensitive: false).firstMatch(line);
  if (doctypeMatch != null) {
    spans.add(TextSpan(text: doctypeMatch.group(1), style: baseStyle));
    spans.add(TextSpan(
      text: doctypeMatch.group(2),
      style: baseStyle.copyWith(color: tokens.doctype),
    ));
    spans.add(TextSpan(text: doctypeMatch.group(3), style: baseStyle));
    return spans;
  }

  int i = 0;
  StringBuffer buffer = StringBuffer();

  while (i < line.length) {
    if (line[i] == '<') {
      if (buffer.isNotEmpty) {
        spans.add(TextSpan(text: buffer.toString(), style: baseStyle));
        buffer.clear();
      }
      int end = line.indexOf('>', i);
      if (end == -1) end = line.length - 1;
      final tagContent = line.substring(i, end + 1);
      spans.addAll(_highlightHtmlTag(tagContent, baseStyle, tokens));
      i = end + 1;
    } else {
      buffer.write(line[i]);
      i++;
    }
  }

  if (buffer.isNotEmpty) {
    spans.add(TextSpan(text: buffer.toString(), style: baseStyle));
  }

  return spans;
}

List<TextSpan> _highlightHtmlTag(String tag, TextStyle baseStyle, _CodeTokenColors tokens) {
  final spans = <TextSpan>[];
  final isClosing = tag.startsWith('</');
  final innerStart = isClosing ? 2 : 1;
  final innerEnd = tag.endsWith('>') ? tag.length - 1 : tag.length;
  final inner = tag.substring(innerStart, innerEnd);

  final nameMatch = RegExp(r'^([a-zA-Z0-9-]+)').firstMatch(inner);
  final tagName = nameMatch?.group(1) ?? '';
  final restStart = nameMatch != null ? nameMatch.group(0)!.length : 0;
  final rest = inner.substring(restStart);

  spans.add(TextSpan(
    text: isClosing ? '</' : '<',
    style: baseStyle.copyWith(color: tokens.punct),
  ));

  if (tagName.isNotEmpty) {
    spans.add(TextSpan(
      text: tagName,
      style: baseStyle.copyWith(color: tokens.tag, fontWeight: FontWeight.w600),
    ));
  }

  final attrRegex = RegExp(r'''([a-zA-Z-]+)(\s*=\s*)("([^"]*)"|'([^']*)')|([a-zA-Z-]+)''');
  int lastIndex = 0;

  for (final m in attrRegex.allMatches(rest)) {
    if (m.start > lastIndex) {
      spans.add(TextSpan(
        text: rest.substring(lastIndex, m.start),
        style: baseStyle.copyWith(color: tokens.punct),
      ));
    }

    if (m.group(1) != null) {
      spans.add(TextSpan(text: m.group(1)!, style: baseStyle.copyWith(color: tokens.attr)));
      spans.add(TextSpan(text: m.group(2)!, style: baseStyle.copyWith(color: tokens.punct)));
      spans.add(TextSpan(text: m.group(3)!, style: baseStyle.copyWith(color: tokens.string)));
    } else if (m.group(6) != null) {
      spans.add(TextSpan(text: m.group(6)!, style: baseStyle.copyWith(color: tokens.attr)));
    }
    lastIndex = m.end;
  }

  if (lastIndex < rest.length) {
    spans.add(TextSpan(
      text: rest.substring(lastIndex),
      style: baseStyle.copyWith(color: tokens.punct),
    ));
  }

  spans.add(TextSpan(
    text: tag.endsWith('/>') ? '/>' : '>',
    style: baseStyle.copyWith(color: tokens.punct),
  ));

  return spans;
}

List<TextSpan> _highlightLineGeneric(String line, List<_TokenPattern> patterns, TextStyle baseStyle) {
  final spans = <TextSpan>[];
  int index = 0;

  while (index < line.length) {
    bool matched = false;

    for (final pattern in patterns) {
      final match = pattern.regex.matchAsPrefix(line, index);
      if (match != null && match.group(0)!.isNotEmpty) {
        final text = match.group(0)!;
        spans.add(TextSpan(
          text: text,
          style: baseStyle.copyWith(
            color: pattern.color,
            fontStyle: pattern.fontStyle,
            fontWeight: pattern.fontWeight,
          ),
        ));
        index = match.end;
        matched = true;
        break;
      }
    }

    if (!matched) {
      spans.add(TextSpan(text: line[index], style: baseStyle));
      index++;
    }
  }

  return spans;
}

List<_TokenPattern> _patternsForLanguage(String language, _CodeTokenColors tokens) {
  switch (language) {
    case 'dart':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'@[a-zA-Z_]\w*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'\\[nrt"\047\\$]'), color: tokens.stringEscape),
        _TokenPattern(RegExp(r'\b0[xX][0-9a-fA-F]+\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\bthis\b|\bsuper\b'), color: tokens.self, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'\b(?:import|export|library|part|show|hide|deferred|as)\b'), color: tokens.keywordImport),
        _TokenPattern(RegExp(r'\b(?:abstract|assert|async|await|break|case|catch|class|const|continue|covariant|default|do|dynamic|else|enum|extends|extension|external|factory|final|finally|for|Function|get|if|implements|in|interface|is|late|mixin|new|null|on|operator|required|rethrow|return|set|static|switch|sync|throw|try|typedef|var|void|while|with|yield)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:int|double|String|bool|List|Map|Set|Object|void|dynamic|Future|Stream|Widget|BuildContext|Duration|Color|Offset|Size|Rect)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\bprint\b(?=\()'), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'=>|==|!=|<=|>=|&&|\|\||\?\?|\.\.\.|\+\+|--|[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'python':
      return [
        _TokenPattern(RegExp(r'#[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'@[a-zA-Z_][\w.]*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'"""[\s\S]*?"""'), color: tokens.string),
        _TokenPattern(RegExp(r"'''[\s\S]*?'''"), color: tokens.string),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'\\[nrt"\047\\]'), color: tokens.stringEscape),
        _TokenPattern(RegExp(r'\b0[xX][0-9a-fA-F]+\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\bself\b|\bcls\b'), color: tokens.self, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'\b(?:import|from|as)\b'), color: tokens.keywordImport),
        _TokenPattern(RegExp(r'\b(?:and|assert|async|await|break|class|continue|def|del|elif|else|except|finally|for|global|if|lambda|nonlocal|not|or|pass|raise|return|try|while|with|yield)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:int|float|str|bool|list|dict|set|tuple|object|bytes|frozenset)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:print|len|range|enumerate|zip|map|filter|sorted|sum|min|max|abs|isinstance|super|open|input|type)\b(?=\()'), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'\b(?:True|False|None)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'==|!=|<=|>=|\*\*|//|->|[+\-*/%=<>!&|^~:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'javascript':
    case 'js':
    case 'jsx':
    case 'typescript':
    case 'ts':
    case 'tsx':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'@[a-zA-Z_]\w*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'`(?:\\`|[^`])*`'), color: tokens.string),
        _TokenPattern(RegExp(r'\\[nrt"\047\\`]'), color: tokens.stringEscape),
        _TokenPattern(RegExp(r'\b0[xX][0-9a-fA-F]+\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\bthis\b'), color: tokens.self, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'\b(?:import|export|from|default)\b'), color: tokens.keywordImport),
        _TokenPattern(RegExp(r'\b(?:var|let|const|function|return|if|else|for|while|do|switch|case|break|continue|new|class|extends|super|typeof|instanceof|in|of|async|await|try|catch|finally|throw|static|get|set|yield|interface|type|enum|implements|public|private|protected|readonly|namespace|declare)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:string|number|boolean|any|void|never|unknown|object|Array|Promise|Map|Set)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:console|Math|JSON|Object|Array|parseInt|parseFloat|setTimeout|setInterval)\b'), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b(?:true|false|null|undefined)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_$]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_$]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'=>|===|!==|==|!=|<=|>=|&&|\|\||\?\?|\.\.\.|\+\+|--|[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'css':
    case 'scss':
      return [
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?(?:px|em|rem|%|vh|vw|s|ms|deg)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'#[0-9a-fA-F]{3,8}\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\.[a-zA-Z_-][\w-]*'), color: tokens.function),
        _TokenPattern(RegExp(r'#[a-zA-Z_-][\w-]*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'[a-zA-Z-]+(?=\s*:)'), color: tokens.attr),
        _TokenPattern(RegExp(r'\b(?:a|abbr|address|area|article|aside|audio|b|base|bdi|bdo|blockquote|body|br|button|canvas|caption|cite|code|col|colgroup|data|datalist|dd|del|details|dfn|dialog|div|dl|dt|em|embed|fieldset|figcaption|figure|footer|form|h1|h2|h3|h4|h5|h6|head|header|hgroup|hr|html|i|iframe|img|input|ins|kbd|label|legend|li|link|main|map|mark|menu|meta|meter|nav|noscript|object|ol|optgroup|option|output|p|picture|pre|progress|q|rp|rt|ruby|s|samp|script|section|select|slot|small|source|span|strong|style|sub|summary|sup|table|tbody|td|template|textarea|tfoot|th|thead|time|title|tr|track|u|ul|var|video|wbr)\b'), color: tokens.tag),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'bash':
    case 'shell':
    case 'sh':
      return [
        _TokenPattern(RegExp(r'#[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'\$\{?[a-zA-Z_]\w*\}?'), color: tokens.property),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:if|then|else|elif|fi|for|while|do|done|case|esac|function|export|readonly|local|return|exit)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:echo|printf|source|cd|ls|grep|awk|sed|curl|wget|cat|mkdir|rm|cp|mv|chmod|pip|npm|flutter|dart|git)\b'), color: tokens.builtin),
        _TokenPattern(RegExp(r'--?[a-zA-Z-]+'), color: tokens.attr),
        _TokenPattern(RegExp(r'[|&;><]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'sql':
      return [
        _TokenPattern(RegExp(r'--[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:SELECT|FROM|WHERE|INSERT|INTO|VALUES|UPDATE|DELETE|CREATE|TABLE|ALTER|DROP|INDEX|VIEW|JOIN|LEFT|RIGHT|INNER|OUTER|ON|AS|AND|OR|NOT|NULL|PRIMARY|KEY|FOREIGN|REFERENCES|ORDER|BY|GROUP|HAVING|LIMIT|OFFSET|UNION|DISTINCT)\b', caseSensitive: false), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:COUNT|SUM|AVG|MIN|MAX|COALESCE|CAST|NOW|CURRENT_DATE)\b', caseSensitive: false), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b(?:int|varchar|char|text|date|datetime|timestamp|decimal|float|double|boolean|bool)\b', caseSensitive: false), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'=|<>|!=|<=|>=|[+\-*/<>]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'markdown':
    case 'md':
      return [
        _TokenPattern(RegExp(r'\[([^\]]+)\]\(([^)]+)\)'), color: tokens.string),
        _TokenPattern(RegExp(r'(\*\*|__)(.*?)\1'), color: tokens.keyword),
        _TokenPattern(RegExp(r'(\*|_)(.*?)\1'), color: tokens.tag),
        _TokenPattern(RegExp(r'^\s{0,3}#{1,6}\s.*$'), color: tokens.type),
        _TokenPattern(RegExp(r'^\s{0,3}>.*$'), color: tokens.comment),
        _TokenPattern(RegExp(r'`[^`]+`'), color: tokens.builtin),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'go':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'`[^`]*`'), color: tokens.string),
        _TokenPattern(RegExp(r'\b0[xX][0-9a-fA-F]+\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:func|package|import|return|if|else|for|range|go|defer|select|case|default|break|continue|switch|type|struct|interface|map|chan|var|const|nil|true|false)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:string|int|float64|bool|byte|rune|error|uint|int8|int16|int32|int64|uint8|uint16|uint32|uint64)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:fmt|len|cap|print|println|append|copy|make|new)\b'), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'==|!=|<=|>=|:=|\+\+|--|[+\-*/%=<>!&|^~]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'rust':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'#\[[^\]]+\]'), color: tokens.decorator),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:fn|let|mut|const|static|if|else|for|while|loop|match|return|impl|trait|struct|enum|pub|use|mod|self|super|crate|where|async|await)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:u8|u16|u32|u64|usize|i8|i16|i32|i64|isize|f32|f64|bool|String|Vec|Option|Result|Box|HashMap)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:println|print|format|vec|panic|assert|Some|None|Ok|Err)\b'), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'=>|==|!=|<=|>=|::|\+\+|--|[+\-*/%=<>!&|^~]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'kotlin':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'@[a-zA-Z_]\w*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:fun|val|var|class|object|interface|enum|data|sealed|if|else|for|while|do|return|when|in|is|as|new|this|super|companion|init|constructor)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:String|Int|Double|Boolean|Float|Long|Short|Byte|Char|Unit|Any|List|Map|Set)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:print|println|require|assert|run|let|apply|also|with)\b'), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'->|==|!=|<=|>=|&&|\|\||\?\?|\+\+|--|[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'swift':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'@[a-zA-Z_]\w*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:func|var|let|class|struct|enum|protocol|extension|if|else|for|while|repeat|return|guard|switch|case|default|break|continue|import|init|self|super|where|as|is|try|catch|throw)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:String|Int|Double|Bool|Float|Character|Array|Dictionary|Set|Optional|Any)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:print|assert|map|filter|reduce|first|last|append|count)\b'), color: tokens.builtin),
        _TokenPattern(RegExp(r'\b(?:true|false|nil)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'->|==|!=|<=|>=|&&|\|\||\.\.\.|\+\+|--|[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'c':
    case 'cpp':
    case 'c++':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])'"), color: tokens.string),
        _TokenPattern(RegExp(r'\b0[xX][0-9a-fA-F]+\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:int|float|double|char|void|bool|auto|long|short|unsigned|signed|size_t|uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:if|else|for|while|do|return|break|continue|switch|case|default|goto|typedef|struct|union|enum|static|const|volatile|extern|inline|sizeof|new|delete|this|class|namespace|using|template|typename)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:true|false|null|NULL|nullptr)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'->|==|!=|<=|>=|&&|\|\||\.\.\.|\+\+|--|[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'csharp':
    case 'cs':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'@[a-zA-Z_]\w*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'\b0[xX][0-9a-fA-F]+\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:int|long|short|byte|float|double|decimal|char|string|bool|void|object|var|dynamic)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:if|else|for|while|do|return|break|continue|switch|case|default|goto|class|struct|enum|interface|namespace|using|public|private|protected|internal|static|readonly|const|virtual|override|abstract|sealed|async|await|try|catch|finally|throw|new|this|base|is|as|in|out|ref)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'=>|==|!=|<=|>=|&&|\|\||\.\.\.|\+\+|--|[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'java':
      return [
        _TokenPattern(RegExp(r'//[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'@[a-zA-Z_]\w*'), color: tokens.decorator),
        _TokenPattern(RegExp(r'\b0[xX][0-9a-fA-F]+\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:int|long|short|byte|float|double|char|boolean|void|String|Object)\b'), color: tokens.type, fontWeight: FontWeight.w500),
        _TokenPattern(RegExp(r'\b(?:if|else|for|while|do|return|break|continue|switch|case|default|class|interface|enum|package|import|public|private|protected|static|final|abstract|synchronized|transient|volatile|try|catch|finally|throw|new|this|super|extends|implements|instanceof)\b'), color: tokens.keyword),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\b[A-Z]\w*(?=\()'), color: tokens.type),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'\.[a-zA-Z_]\w*(?!\()'), color: tokens.property),
        _TokenPattern(RegExp(r'->|==|!=|<=|>=|&&|\|\||\.\.\.|\+\+|--|[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'json':
      return [
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'[{}[\]\,:]'), color: tokens.punct),
      ];

    case 'yaml':
    case 'yml':
      return [
        _TokenPattern(RegExp(r'#[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'[:\-]'), color: tokens.punct),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'toml':
      return [
        _TokenPattern(RegExp(r'#[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b(?:true|false|null)\b'), color: tokens.constant),
        _TokenPattern(RegExp(r'\[\[?.*?\]\]?'), color: tokens.type),
        _TokenPattern(RegExp(r'='), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    case 'ini':
      return [
        _TokenPattern(RegExp(r'#[^\n]*|;[^\n]*'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\[([^\]]+)\]'), color: tokens.type),
        _TokenPattern(RegExp(r'='), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];

    default:
      return [
        _TokenPattern(RegExp(r'//[^\n]*|#[^\n]*|/\*.*?\*/'), color: tokens.comment, fontStyle: FontStyle.italic),
        _TokenPattern(RegExp(r'"(?:\\.|[^"\\])*"'), color: tokens.string),
        _TokenPattern(RegExp(r"'(?:\\.|[^'\\])*'"), color: tokens.string),
        _TokenPattern(RegExp(r'\b\d+(?:\.\d+)?\b'), color: tokens.number),
        _TokenPattern(RegExp(r'\b[a-zA-Z_]\w*(?=\()'), color: tokens.function),
        _TokenPattern(RegExp(r'[+\-*/%=<>!&|^~?:]'), color: tokens.operatorColor),
        _TokenPattern(RegExp(r'[^\s\w]'), color: tokens.punct),
      ];
  }
}
