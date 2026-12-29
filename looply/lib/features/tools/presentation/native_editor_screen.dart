import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/localization/app_localization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/app_loader.dart';
import '../../../shared/widgets/app_snackbar.dart';
import '../../browser/navigation/browser_navigation.dart';

enum _NativeEditorKind { document, spreadsheet }

class DocumentEditorScreen extends StatelessWidget {
  const DocumentEditorScreen({super.key});

  @override
  Widget build(BuildContext context) => const _NativeEditorScreen(
        kind: _NativeEditorKind.document,
      );
}

class SpreadsheetEditorScreen extends StatelessWidget {
  const SpreadsheetEditorScreen({super.key});

  @override
  Widget build(BuildContext context) => const _NativeEditorScreen(
        kind: _NativeEditorKind.spreadsheet,
      );
}

class _NativeEditorScreen extends StatefulWidget {
  const _NativeEditorScreen({required this.kind});

  final _NativeEditorKind kind;

  @override
  State<_NativeEditorScreen> createState() => _NativeEditorScreenState();
}

class _NativeEditorScreenState extends State<_NativeEditorScreen> {
  MethodChannel? _channel;
  Timer? _loadPoll;
  bool _pageReady = false;
  bool _loadFailed = false;
  bool _saving = false;
  bool _sharing = false;
  bool _handlingImage = false;
  String? _activeDraftName;

  bool get _isDocument => widget.kind == _NativeEditorKind.document;
  String get _extension => _isDocument ? 'bdoc' : 'bsheet';
  String get _draftName => _isDocument ? 'document.bdoc' : 'spreadsheet.bsheet';
  String get _title => _isDocument
      ? appText('document_editor', context)
      : appText('spreadsheet_editor', context);

  @override
  void dispose() {
    _loadPoll?.cancel();
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  void _onPlatformViewCreated(int viewId) {
    final channel = MethodChannel('browseit/editor_webview/$viewId');
    _channel = channel;
    channel.setMethodCallHandler(_handleNativeCall);
    unawaited(_pollNativeLoad(channel));
  }

  Future<void> _pollNativeLoad(MethodChannel channel) async {
    _loadPoll?.cancel();
    var attempts = 0;
    _loadPoll = Timer.periodic(const Duration(milliseconds: 350), (timer) async {
      if (!mounted || channel != _channel) {
        timer.cancel();
        return;
      }
      attempts++;
      try {
        final state = await channel.invokeMapMethod<String, dynamic>('getLoadState');
        if (state?['pageLoaded'] == true) {
          timer.cancel();
          await _onPageLoaded(channel);
          return;
        }
        if (state?['pageLoadFailed'] == true) {
          timer.cancel();
          if (mounted) setState(() => _loadFailed = true);
          return;
        }
      } catch (_) {
        // A primeira consulta pode ocorrer antes da ligação nativa ficar pronta.
      }
      if (attempts >= 40) {
        timer.cancel();
        if (mounted && !_pageReady) setState(() => _loadFailed = true);
      }
    });
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'event') return;
    final raw = call.arguments;
    Map<String, dynamic>? message;
    try {
      if (raw is String) {
        message = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } else if (raw is Map) {
        message = Map<String, dynamic>.from(raw);
      }
    } catch (_) {
      return;
    }
    if (message == null || !mounted) return;

    final handler = message['handler']?.toString();
    final args = message['args'] is List ? message['args'] as List : const <dynamic>[];
    switch (handler) {
      case 'saveDocument':
        final content = args.isEmpty ? '' : args.first?.toString() ?? '';
        unawaited(_saveDraft(content, showFeedback: false));
        break;
      case 'shareDocument':
      case 'shareSheet':
        unawaited(_shareCurrentFile());
        break;
      case 'pickImage':
        unawaited(_pickAndInsertImage());
        break;
      case 'exportCsv':
        final csv = args.isEmpty ? '' : args.first?.toString() ?? '';
        final name = args.length > 1 ? args[1].toString() : 'sheet.csv';
        unawaited(_shareGeneratedFile(csv, name, 'text/csv'));
        break;
    }

    final event = message['event']?.toString();
    if (event == 'pageLoaded') {
      final channel = _channel;
      if (channel != null) await _onPageLoaded(channel);
    } else if (event == 'loadError') {
      setState(() => _loadFailed = true);
    } else if (event == 'openUrl') {
      final url = message['url']?.toString() ?? '';
      final uri = Uri.tryParse(url);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
        openOrbitTab(context, uri.toString(), title: uri.host);
      }
    }
  }

  Future<File> _draftFile() async {
    final root = await getApplicationDocumentsDirectory();
    final folder = Directory('${root.path}/BrowseIt/Editors');
    if (!await folder.exists()) await folder.create(recursive: true);
    final fileName = _activeDraftName ?? _draftName;
    return File('${folder.path}/$fileName');
  }

  Future<void> _onPageLoaded(MethodChannel channel) async {
    if (!mounted || channel != _channel || _pageReady) return;
    try {
      final file = await _draftFile();
      if (await file.exists()) {
        final saved = await file.readAsString();
        if (saved.trim().isNotEmpty) {
          await channel.invokeMethod<void>('setContent', saved);
        }
      }
      final dark = Theme.of(context).brightness == Brightness.dark;
      await channel.invokeMethod<void>('setTheme', dark ? 'dark' : 'light');
      await channel.invokeMethod<void>('prepareDisplay');
    } catch (_) {
      // A missing or damaged draft must not prevent the editor from opening.
    }
    if (mounted && channel == _channel) {
      setState(() {
        _pageReady = true;
        _loadFailed = false;
      });
    }
  }

  Future<String?> _readEditorContent() async {
    final channel = _channel;
    if (channel == null || !_pageReady) return null;
    try {
      return await channel.invokeMethod<String>('getContent');
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveDraft(String content, {bool showFeedback = true}) async {
    if (_saving || !mounted) return;
    _saving = true;
    try {
      final file = await _draftFile();
      await file.writeAsString(content, flush: true);
      if (showFeedback && mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(appText('saved_successfully', context))),
        );
      }
    } catch (error) {
      if (showFeedback && mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(appText('save_failed', context))),
        );
      }
    } finally {
      _saving = false;
    }
  }

  Future<void> _saveNow() async {
    final content = await _readEditorContent();
    if (content == null) return;
    await _saveDraft(content);
  }

  Future<void> _shareCurrentFile() async {
    if (_sharing) return;
    _sharing = true;
    try {
      final content = await _readEditorContent();
      if (content != null) await _saveDraft(content, showFeedback: false);
      final file = await _draftFile();
      if (!await file.exists()) {
        await file.writeAsString(_emptyContent, flush: true);
      }
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path)],
          title: _title,
        ),
      );
    } catch (_) {
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(appText('share_failed', context))),
        );
      }
    } finally {
      _sharing = false;
    }
  }

  String get _emptyContent => _isDocument
      ? jsonEncode(<String, Object>{
          'pagesHtml': <String>['<p><br></p>'],
          'settings': <String, Object>{},
          'zoomLocked': false,
        })
      : jsonEncode(<String, Object>{
          'cells': <String, Object>{},
          'floats': <String, Object>{},
          'workbook': <String, Object>{
            'sheets': <String, Object>{
              'sheet_1': <String, Object>{
                'name': 'Folha1',
                'cells': <String, Object>{},
                'floats': <String, Object>{},
              },
            },
            'activeSheetId': 'sheet_1',
          },
        });

  Future<void> _openFile() async {
    final extensions = _isDocument
        ? <String>['bdoc', 'html', 'htm', 'txt']
        : <String>['bsheet', 'csv', 'txt'];
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensions,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final selected = result.files.single;
      final bytes = selected.bytes ??
          (selected.path == null ? null : await File(selected.path!).readAsBytes());
      if (bytes == null) throw const FileSystemException('Não foi possível ler o ficheiro.');

      final content = utf8.decode(bytes, allowMalformed: true);
      final extension = (selected.extension ?? '').toLowerCase();
      final editorContent = _isDocument && (extension == 'html' || extension == 'htm')
          ? jsonEncode(<String, Object>{
              'pagesHtml': <String>[content],
              'settings': <String, Object>{},
              'zoomLocked': false,
            })
          : (_isDocument && extension == 'txt'
              ? jsonEncode(<String, Object>{
                  'pagesHtml': <String>['<p>${_escapeHtml(content.replaceAll('\r', '')).replaceAll('\n', '<br>')}</p>'],
                  'settings': <String, Object>{},
                  'zoomLocked': false,
                })
              : (!_isDocument && (extension == 'csv' || extension == 'txt')
                  ? _csvToSheetPayload(
                      content,
                      delimiter: extension == 'txt' &&
                              content.split(RegExp(r'\r?\n')).first.contains('\t')
                          ? '\t'
                          : ',',
                    )
                  : content));
      final baseName = selected.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      final safeBaseName = baseName
          .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      _activeDraftName = '${safeBaseName.isEmpty ? 'Documento' : safeBaseName}.$_extension';
      await _saveDraft(editorContent, showFeedback: false);
      await _channel?.invokeMethod<void>('setContent', editorContent);
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(appText('file_opened', context))),
        );
      }
    } catch (error) {
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text('${appText('open_failed', context)} $error')),
        );
      }
    }
  }

  String _escapeHtml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  String _csvToSheetPayload(String csv, {String delimiter = ','}) {
    final rows = <List<String>>[];
    var row = <String>[];
    var field = StringBuffer();
    var quoted = false;

    for (var index = 0; index < csv.length; index++) {
      final character = csv[index];
      if (character == '"') {
        if (quoted && index + 1 < csv.length && csv[index + 1] == '"') {
          field.write('"');
          index++;
        } else {
          quoted = !quoted;
        }
      } else if (!quoted && character == delimiter) {
        row.add(field.toString());
        field = StringBuffer();
      } else if (!quoted && (character == '\n' || character == '\r')) {
        if (character == '\r' && index + 1 < csv.length && csv[index + 1] == '\n') {
          index++;
        }
        row.add(field.toString());
        if (row.any((value) => value.isNotEmpty)) rows.add(row);
        row = <String>[];
        field = StringBuffer();
      } else {
        field.write(character);
      }
    }
    row.add(field.toString());
    if (row.any((value) => value.isNotEmpty)) rows.add(row);

    final cells = <String, Object>{};
    String columnName(int zeroBased) {
      var value = zeroBased + 1;
      var name = '';
      while (value > 0) {
        value--;
        name = String.fromCharCode(65 + (value % 26)) + name;
        value ~/= 26;
      }
      return name;
    }

    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      for (var columnIndex = 0; columnIndex < rows[rowIndex].length; columnIndex++) {
        final key = '${columnName(columnIndex)}${rowIndex + 1}';
        cells[key] = <String, Object>{'value': rows[rowIndex][columnIndex].trim()};
      }
    }
    return jsonEncode(<String, Object>{
      'cells': cells,
      'floats': <String, Object>{},
      'workbook': <String, Object>{
        'sheets': <String, Object>{
          'sheet_1': <String, Object>{
            'name': 'Folha1',
            'cells': cells,
            'floats': <String, Object>{},
          },
        },
        'activeSheetId': 'sheet_1',
      },
    });
  }

  Future<void> _pickAndInsertImage() async {
    if (_handlingImage) return;
    _handlingImage = true;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final selected = result.files.single;
      final bytes = selected.bytes ??
          (selected.path == null ? null : await File(selected.path!).readAsBytes());
      if (bytes == null) throw const FileSystemException('Imagem indisponível.');
      final extension = (selected.extension ?? 'png').toLowerCase();
      final mime = switch (extension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        'bmp' => 'image/bmp',
        _ => 'image/png',
      };
      await _channel?.invokeMethod<void>(
        'insertImage',
        'data:$mime;base64,${base64Encode(bytes)}',
      );
    } catch (_) {
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(appText('image_insert_failed', context))),
        );
      }
    } finally {
      _handlingImage = false;
    }
  }

  Future<void> _shareGeneratedFile(String content, String name, String mime) async {
    try {
      final root = await getApplicationDocumentsDirectory();
      final folder = Directory('${root.path}/BrowseIt/Exports');
      if (!await folder.exists()) await folder.create(recursive: true);
      final safeName = name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = File('${folder.path}/$safeName');
      await file.writeAsString(content, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: mime)],
          title: safeName,
        ),
      );
    } catch (_) {
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(appText('export_failed', context))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = pageBg(context);
    final text = mainText(context);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: appText('back', context),
          onPressed: () => Navigator.of(context).maybePop(),
          icon: AppSvgIcon('back', color: text, size: 23),
        ),
        title: Text(
          _title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: text, fontSize: 19, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: appText('open_file', context),
            onPressed: _pageReady ? _openFile : null,
            icon: Icon(Icons.folder_open_outlined, color: text, size: 21),
          ),
          IconButton(
            tooltip: appText('save', context),
            onPressed: _pageReady ? _saveNow : null,
            icon: Icon(Icons.save_outlined, color: text, size: 21),
          ),
          IconButton(
            tooltip: appText('share', context),
            onPressed: _pageReady ? _shareCurrentFile : null,
            icon: Icon(Icons.share_outlined, color: text, size: 21),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (Platform.isAndroid)
            AndroidView(
              viewType: 'browseit/editor_webview',
              creationParams: <String, Object>{
                'kind': _isDocument ? 'document' : 'spreadsheet',
                'isDark': dark,
              },
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: _onPlatformViewCreated,
            )
          else
            Center(
              child: Text(
                appText('editor_android_only', context),
                style: TextStyle(color: text),
              ),
            ),
          if (Platform.isAndroid && !_pageReady)
            Positioned.fill(
              child: ColoredBox(
                color: background,
                child: Center(
                  child: _loadFailed
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.error_outline, color: mutedText(context), size: 34),
                            const SizedBox(height: 12),
                            Text(appText('editor_load_failed', context), style: TextStyle(color: text)),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: () async {
                                final channel = _channel;
                                setState(() {
                                  _loadFailed = false;
                                  _pageReady = false;
                                });
                                if (channel != null) {
                                  try {
                                    await channel.invokeMethod<void>('reload');
                                    unawaited(_pollNativeLoad(channel));
                                  } catch (_) {
                                    if (mounted) setState(() => _loadFailed = true);
                                  }
                                }
                              },
                              child: Text(appText('retry', context)),
                            ),
                          ],
                        )
                      : BrowseItLoader(size: 34, strokeWidth: 2.6, color: accentColor(context)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
