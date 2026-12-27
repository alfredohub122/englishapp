part of '../app_models.dart';

enum DownloadStatus { pending, downloading, completed, failed }

class DownloadEntry {
  DownloadEntry({
    required this.id,
    required this.url,
    required this.filename,
    this.mimeType,
    this.localPath,
    this.status = DownloadStatus.pending,
    this.progress = 0,
    this.errorMessage,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String url;
  String filename;
  String? mimeType;
  String? localPath;
  DownloadStatus status;
  double progress;
  String? errorMessage;
  final DateTime createdAt;

  static const Map<String, List<String>> _extensionGroups = {
    'image': ['.png', '.jpg', '.jpeg', '.gif', '.webp', '.avif', '.heic', '.heif', '.bmp', '.svg'],
    'video': ['.mp4', '.mov', '.mkv', '.webm', '.avi', '.m4v'],
    'audio': ['.mp3', '.wav', '.m4a', '.ogg', '.flac', '.aac'],
    'archive': ['.zip', '.rar', '.7z', '.tar', '.gz', '.bz2', '.xz', '.apk', '.jar', '.epub'],
    'code': ['.dart', '.js', '.ts', '.py', '.java', '.kt', '.html', '.css',
             '.json', '.xml', '.yaml', '.yml', '.c', '.cpp', '.h', '.swift'],
    'pdf': ['.pdf'],
    'doc': ['.doc', '.docx', '.txt', '.rtf'],
  };

  String get _extension {
    final lower = filename.toLowerCase();
    final dot = lower.lastIndexOf('.');
    return dot < 0 ? '' : lower.substring(dot);
  }

  bool _isGroup(String group) => _extensionGroups[group]!.contains(_extension);

  bool get isImage => _isGroup('image');
  bool get isVideo => _isGroup('video');
  bool get isAudio => _isGroup('audio');
  bool get isArchive => _isGroup('archive');
  bool get isCode => _isGroup('code');
  bool get isPdf => _isGroup('pdf');
  bool get isDocument => _isGroup('doc');

  IconData get icon {
    if (isImage) return AppIcons.image;
    if (isVideo) return AppIcons.browser;
    if (isAudio) return AppIcons.microphone;
    if (isArchive) return AppIcons.downloadSimple;
    if (isCode) return AppIcons.list;
    if (isPdf) return AppIcons.fileArrowUp;
    if (isDocument) return AppIcons.fileArrowUp;
    return AppIcons.fileArrowUp;
  }

  bool get canOpenLocally =>
      status == DownloadStatus.completed && localPath != null && localPath!.isNotEmpty;
}

/// Controla downloads reais: faz a requisição HTTP, grava os bytes em disco
/// na pasta de documentos da app, e acompanha o progresso em tempo real.
/// Antes desta classe, o app só registava que uma URL de download tinha sido
/// detectada pelo WebView — nenhum byte era de facto transferido nem gravado.
class DownloadsController extends ChangeNotifier {
  static const String _storageKey = 'looply_downloads_v1';
  final List<DownloadEntry> _entries = [];
  final Map<String, http.Client> _activeClients = {};
  Timer? _persistTimer;
  bool _nativeBridgeAttached = false;

  static const MethodChannel _nativeDownloadChannel = MethodChannel('looply/native_downloads');
  static const MethodChannel _publicDownloadChannel = MethodChannel('looply/public_downloads');

  List<DownloadEntry> get entries => List.unmodifiable(_entries.reversed);

  Future<Directory> _downloadsDirectory() async {
    final support = await getApplicationDocumentsDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}downloads');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  String _generateId() => '${DateTime.now().microsecondsSinceEpoch}_${_entries.length}';

  String _safeFileName(String filename, String id) {
    final cleaned = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty ? id : '${id}_$cleaned';
  }

  Future<void> restore() async {
    _entries.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is! Map) continue;
            final id = item['id'];
            final url = item['url'];
            final filename = item['filename'];
            if (id is! String || url is! String || filename is! String) continue;
            final localPath = item['localPath'] is String ? item['localPath'] as String : null;
            // Um download marcado como concluído cujo ficheiro já não existe
            // no disco (ex: app reinstalada, cache limpa) é reclassificado
            // como falhado, para não oferecer abrir um ficheiro inexistente.
            var status = DownloadStatus.values.firstWhere(
              (value) => value.name == item['status'],
              orElse: () => DownloadStatus.failed,
            );
            if (status == DownloadStatus.completed) {
              final exists = localPath != null && await File(localPath).exists();
              if (!exists) status = DownloadStatus.failed;
            }
            _entries.add(DownloadEntry(
              id: id,
              url: url,
              filename: filename,
              mimeType: item['mimeType'] is String ? item['mimeType'] as String : null,
              localPath: localPath,
              status: status,
              progress: status == DownloadStatus.completed ? 1 : 0,
              createdAt: item['createdAt'] is String ? DateTime.tryParse(item['createdAt'] as String) : null,
            ));
          }
        }
      }
    } catch (_) {
      // Downloads corrompidos não impedem a abertura do navegador.
    }
    _attachNativeDownloadBridge();
    notifyListeners();
  }

  void _attachNativeDownloadBridge() {
    if (_nativeBridgeAttached) return;
    _nativeBridgeAttached = true;
    _nativeDownloadChannel.setMethodCallHandler((call) async {
      if (call.method != 'downloadRequested') return null;
      final raw = call.arguments;
      if (raw is! Map) return null;
      final url = raw['url']?.toString() ?? '';
      if (url.isEmpty) return null;
      final rawHeaders = raw['headers'];
      final headers = <String, String>{};
      if (rawHeaders is Map) {
        for (final entry in rawHeaders.entries) {
          if (entry.key is String && entry.value != null) {
            headers[entry.key as String] = entry.value.toString();
          }
        }
      }
      register(
        url: url,
        filename: raw['filename']?.toString(),
        mimeType: raw['mimeType']?.toString(),
        requestHeaders: headers,
      );
      return true;
    });
    // Confirma ao Kotlin que o handler Dart já está instalado. Pedidos feitos
    // antes deste ponto ficam em fila nativa e são entregues após o ping.
    unawaited(_nativeDownloadChannel.invokeMethod<bool>('ping').then<void>((_) {}).catchError((Object _) {}));
  }

  /// Ponto de entrada chamado pelo onDownloadStartRequest do WebView.
  /// Cria a entrada, dispara o download real em segundo plano e devolve
  /// imediatamente — a UI acompanha o progresso através dos listeners.
  String register({
    required String url,
    String? filename,
    String? mimeType,
    Map<String, String>? requestHeaders,
  }) {
    final id = _generateId();
    final resolvedName = (filename?.trim().isNotEmpty ?? false)
        ? filename!.trim()
        : _filenameFromUrl(url);
    final entry = DownloadEntry(
      id: id,
      url: url,
      filename: resolvedName,
      mimeType: mimeType,
      status: DownloadStatus.pending,
    );
    _entries.add(entry);
    notifyListeners();
    unawaited(_download(entry, requestHeaders: requestHeaders ?? const <String, String>{}));
    _schedulePersist();
    return id;
  }

  String _filenameFromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final last = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
      if (last.trim().isNotEmpty) return last;
    } catch (_) {}
    return 'ficheiro_${DateTime.now().millisecondsSinceEpoch}';
  }


  String? _filenameFromContentDisposition(String? header) {
    if (header == null || header.trim().isEmpty) return null;
    final extended = RegExp(r"filename\*\s*=\s*(?:UTF-8''|[^']*'[^']*'')?([^;]+)", caseSensitive: false)
        .firstMatch(header)
        ?.group(1);
    final plain = RegExp(r'filename\s*=\s*"?([^";]+)', caseSensitive: false)
        .firstMatch(header)
        ?.group(1);
    var value = (extended ?? plain)?.trim();
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('"') || value.startsWith("'")) value = value.substring(1);
    if (value.endsWith('"') || value.endsWith("'")) value = value.substring(0, value.length - 1);
    try {
      value = Uri.decodeComponent(value);
    } catch (_) {}
    value = value!.split('/').last.split('\\').last.trim();
    return value.isEmpty ? null : value;
  }

  String? _usableMimeType(String? raw) {
    final value = raw?.split(';').first.trim().toLowerCase();
    if (value == null ||
        value.isEmpty ||
        value == 'application/octet-stream' ||
        value == 'binary/octet-stream' ||
        value == 'application/download' ||
        value == 'application/x-download' ||
        value == '*/*') {
      return null;
    }
    return value.contains('/') ? value : null;
  }

  String? _mimeFromExtension(String filename) => _guessMimeType(filename);

  String? _extensionForMime(String? mime) {
    const extensions = <String, String>{
      'image/jpeg': '.jpg',
      'image/png': '.png',
      'image/gif': '.gif',
      'image/webp': '.webp',
      'image/avif': '.avif',
      'image/heic': '.heic',
      'image/bmp': '.bmp',
      'image/svg+xml': '.svg',
      'video/mp4': '.mp4',
      'video/webm': '.webm',
      'video/quicktime': '.mov',
      'audio/mpeg': '.mp3',
      'audio/mp4': '.m4a',
      'audio/wav': '.wav',
      'audio/ogg': '.ogg',
      'audio/flac': '.flac',
      'application/pdf': '.pdf',
      'application/zip': '.zip',
      'application/x-rar-compressed': '.rar',
      'application/vnd.rar': '.rar',
      'application/x-7z-compressed': '.7z',
      'application/x-tar': '.tar',
      'application/wasm': '.wasm',
      'application/x-sqlite3': '.sqlite',
      'application/rtf': '.rtf',
      'application/gzip': '.gz',
      'application/x-gzip': '.gz',
      'application/vnd.android.package-archive': '.apk',
      'application/json': '.json',
      'application/xml': '.xml',
      'text/xml': '.xml',
      'text/html': '.html',
      'text/plain': '.txt',
      'text/css': '.css',
      'text/javascript': '.js',
      'application/javascript': '.js',
      'application/msword': '.doc',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document': '.docx',
      'application/vnd.ms-excel': '.xls',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': '.xlsx',
      'application/vnd.ms-powerpoint': '.ppt',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation': '.pptx',
    };
    return extensions[mime?.toLowerCase()];
  }

  String _correctDownloadFilename(String rawName, String? mime) {
    var name = rawName.trim().split('/').last.split('\\').last;
    name = name.replaceAll(RegExp(r'[\x00-\x1F]'), '').trim();
    if (name.isEmpty) name = 'ficheiro_${DateTime.now().millisecondsSinceEpoch}';
    final expectedExtension = _extensionForMime(mime);
    if (expectedExtension == null) return name;

    final dot = name.lastIndexOf('.');
    final currentExtension = dot >= 0 ? name.substring(dot).toLowerCase() : '';
    const genericExtensions = <String>{'.bin', '.dat', '.download', '.tmp', '.file'};
    final currentMime = _mimeFromExtension(name);
    if (currentExtension.isEmpty ||
        genericExtensions.contains(currentExtension) ||
        (currentMime != null && currentMime != mime)) {
      final base = dot > 0 ? name.substring(0, dot) : name;
      return '$base$expectedExtension';
    }
    return name;
  }

  String? _sniffMimeType(List<int> bytes) {
    bool starts(List<int> signature) => bytes.length >= signature.length &&
        List<int>.generate(signature.length, (i) => bytes[i]).toString() == signature.toString();
    bool asciiAt(int offset, String text) {
      final signature = text.codeUnits;
      return bytes.length >= offset + signature.length &&
          List<int>.generate(signature.length, (i) => bytes[offset + i]).toString() == signature.toString();
    }

    if (starts(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return 'image/png';
    if (starts(const <int>[0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (starts(const <int>[0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C])) return 'application/x-7z-compressed';
    if (asciiAt(0, 'Rar!')) return 'application/vnd.rar';
    if (starts(const <int>[0x1F, 0x8B])) return 'application/gzip';
    if (asciiAt(0, '\x00asm')) return 'application/wasm';
    if (asciiAt(0, 'SQLite format 3\x00')) return 'application/x-sqlite3';
    if (asciiAt(0, '{\\rtf') || asciiAt(0, '{\\RTF')) return 'application/rtf';
    if (asciiAt(257, 'ustar')) return 'application/x-tar';
    if (asciiAt(0, 'GIF87a') || asciiAt(0, 'GIF89a')) return 'image/gif';
    if (asciiAt(0, 'RIFF') && asciiAt(8, 'WEBP')) return 'image/webp';
    if (asciiAt(0, 'BM')) return 'image/bmp';
    if (asciiAt(0, '%PDF-')) return 'application/pdf';
    if (asciiAt(0, 'PK\x03\x04') || asciiAt(0, 'PK\x05\x06') || asciiAt(0, 'PK\x07\x08')) return 'application/zip';
    if (asciiAt(4, 'ftyp')) {
      if (asciiAt(8, 'avif') || asciiAt(8, 'avis')) return 'image/avif';
      if (asciiAt(8, 'heic') || asciiAt(8, 'heix') || asciiAt(8, 'hevc')) return 'image/heic';
      if (asciiAt(8, 'M4A ') || asciiAt(8, 'M4B ')) return 'audio/mp4';
      return 'video/mp4';
    }
    if (asciiAt(0, 'OggS')) return 'audio/ogg';
    if (asciiAt(0, 'ID3')) return 'audio/mpeg';
    if (asciiAt(0, 'fLaC')) return 'audio/flac';
    if (asciiAt(0, 'RIFF') && asciiAt(8, 'WAVE')) return 'audio/wav';

    final prefix = String.fromCharCodes(bytes.take(256)).trimLeft().toLowerCase();
    if (prefix.startsWith('<svg') || (prefix.startsWith('<?xml') && prefix.contains('<svg'))) return 'image/svg+xml';
    return null;
  }

  Future<void> _download(
    DownloadEntry entry, {
    Map<String, String> requestHeaders = const <String, String>{},
  }) async {
    final client = http.Client();
    _activeClients[entry.id] = client;
    entry.status = DownloadStatus.downloading;
    notifyListeners();
    unawaited(BrowseItNotifications.downloadStarted(entry.id, entry.filename));

    File? temporaryFile;
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(entry.url));
      request.headers.addAll(requestHeaders);
      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}');
      }

      final responseFilename = _filenameFromContentDisposition(response.headers['content-disposition']);
      final headerName = responseFilename ?? entry.filename;
      final headerMime = _usableMimeType(response.headers['content-type']) ??
          _usableMimeType(entry.mimeType) ??
          _mimeFromExtension(headerName);

      final directory = await _downloadsDirectory();
      temporaryFile = File('${directory.path}${Platform.pathSeparator}${entry.id}.part');
      if (await temporaryFile.exists()) await temporaryFile.delete();
      sink = temporaryFile.openWrite();

      final total = response.contentLength ?? 0;
      var received = 0;
      var lastNotify = DateTime.now();
      var lastNotificationAt = DateTime.fromMillisecondsSinceEpoch(0);
      var lastNotificationPercent = -1;
      final signature = <int>[];

      await response.stream.listen(
        (chunk) {
          sink!.add(chunk);
          if (signature.length < 1024) signature.addAll(chunk.take(1024 - signature.length));
          received += chunk.length;
          if (total > 0) {
            entry.progress = (received / total).clamp(0.0, 1.0).toDouble();
            final now = DateTime.now();
            if (now.difference(lastNotify).inMilliseconds > 120) {
              lastNotify = now;
              notifyListeners();
            }
            final percent = (entry.progress * 100).floor();
            if (percent != lastNotificationPercent &&
                now.difference(lastNotificationAt).inMilliseconds >= 900) {
              lastNotificationPercent = percent;
              lastNotificationAt = now;
              unawaited(BrowseItNotifications.downloadProgress(entry.id, entry.filename, entry.progress));
            }
          }
        },
        onError: (Object error) => throw error,
        cancelOnError: true,
      ).asFuture<void>();

      await sink.flush();
      await sink.close();
      sink = null;

      // Assinaturas reais prevalecem sobre MIME genérico. Formatos Office,
      // APK, EPUB e semelhantes também usam contêiner ZIP, portanto a extensão
      // específica já conhecida deve ser preservada nesses casos.
      final sniffedMime = _sniffMimeType(signature);
      final extensionMime = _mimeFromExtension(headerName);
      final headerSpecificExtension = _extensionForMime(headerMime);
      final resolvedMime = sniffedMime == 'application/zip'
          ? (extensionMime != null && extensionMime != 'application/zip'
              ? extensionMime
              : headerSpecificExtension != null && headerMime != 'application/zip'
                  ? headerMime
                  : sniffedMime)
          : sniffedMime ?? headerMime ?? extensionMime;
      final canonicalName = _correctDownloadFilename(headerName, resolvedMime);
      final finalName = _safeFileName(canonicalName, entry.id);
      final finalFile = File('${directory.path}${Platform.pathSeparator}$finalName');
      if (await finalFile.exists()) await finalFile.delete();
      final savedFile = await temporaryFile.rename(finalFile.path);

      entry.filename = canonicalName;
      entry.mimeType = resolvedMime ?? entry.mimeType ?? _guessMimeType(canonicalName);
      entry.localPath = savedFile.path;
      // Mantém uma cópia privada para a biblioteca interna do BrowseIt e,
      // em Android 10+, publica também o ficheiro na pasta pública do telefone
      // (Downloads/Pictures/Movies/Music/BrowseIt), para aparecer nas apps do sistema.
      try {
        await _publicDownloadChannel.invokeMethod<Object?>('publishFile', <String, Object?>{
          'path': savedFile.path,
          'name': canonicalName,
          'mimeType': entry.mimeType,
        });
      } catch (_) {
        // A transferência interna continua válida mesmo que o fabricante do
        // Android bloqueie a publicação na biblioteca partilhada.
      }
      entry.progress = 1;
      entry.status = DownloadStatus.completed;
      unawaited(BrowseItNotifications.downloadCompleted(entry.id, entry.filename));
    } catch (error) {
      try {
        await sink?.close();
        if (temporaryFile != null && await temporaryFile.exists()) await temporaryFile.delete();
      } catch (_) {}
      entry.status = DownloadStatus.failed;
      entry.errorMessage = error.toString();
      unawaited(BrowseItNotifications.downloadFailed(entry.id, entry.filename));
    } finally {
      _activeClients.remove(entry.id);
      client.close();
      notifyListeners();
      _schedulePersist();
    }
  }

  String? _guessMimeType(String filename) {
    final lower = filename.toLowerCase();
    const map = {
      '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
      '.gif': 'image/gif', '.webp': 'image/webp', '.avif': 'image/avif', '.heic': 'image/heic', '.heif': 'image/heic',
      '.bmp': 'image/bmp', '.svg': 'image/svg+xml', '.mp4': 'video/mp4',
      '.webm': 'video/webm', '.mov': 'video/quicktime', '.pdf': 'application/pdf',
      '.zip': 'application/zip', '.rar': 'application/vnd.rar', '.7z': 'application/x-7z-compressed', '.tar': 'application/x-tar', '.gz': 'application/gzip', '.wasm': 'application/wasm', '.sqlite': 'application/x-sqlite3', '.rtf': 'application/rtf',
      '.mp3': 'audio/mpeg', '.m4a': 'audio/mp4', '.wav': 'audio/wav', '.ogg': 'audio/ogg',
      '.flac': 'audio/flac', '.txt': 'text/plain', '.json': 'application/json', '.apk': 'application/vnd.android.package-archive',
      '.html': 'text/html', '.xml': 'application/xml', '.css': 'text/css', '.js': 'text/javascript',
      '.doc': 'application/msword', '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      '.xls': 'application/vnd.ms-excel', '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      '.ppt': 'application/vnd.ms-powerpoint', '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    };
    for (final entry in map.entries) {
      if (lower.endsWith(entry.key)) return entry.value;
    }
    return null;
  }

  void cancel(String id) {
    _activeClients[id]?.close();
    _activeClients.remove(id);
    for (final entry in _entries) {
      if (entry.id == id && entry.status == DownloadStatus.downloading) {
        entry.status = DownloadStatus.failed;
        entry.errorMessage = 'Cancelado';
      }
    }
    notifyListeners();
    _schedulePersist();
  }

  Future<void> remove(String id) async {
    final index = _entries.indexWhere((entry) => entry.id == id);
    if (index < 0) return;
    final entry = _entries[index];
    _activeClients[id]?.close();
    _activeClients.remove(id);
    if (entry.localPath != null) {
      try {
        final file = File(entry.localPath!);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    _entries.removeAt(index);
    notifyListeners();
    _schedulePersist();
  }

  Future<void> clear() async {
    for (final entry in _entries) {
      _activeClients[entry.id]?.close();
      if (entry.localPath != null) {
        try {
          final file = File(entry.localPath!);
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    }
    _activeClients.clear();
    _entries.clear();
    notifyListeners();
    _schedulePersist();
  }

  Future<void> flushPersistence() {
    _persistTimer?.cancel();
    return _persistNow();
  }

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 70), _persistNow);
  }

  Future<void> _persistNow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = _entries.map((entry) => <String, Object?>{
        'id': entry.id,
        'url': entry.url,
        'filename': entry.filename,
        'mimeType': entry.mimeType,
        'localPath': entry.localPath,
        'status': entry.status.name,
        'createdAt': entry.createdAt.toIso8601String(),
      }).toList();
      await prefs.setString(_storageKey, jsonEncode(payload));
    } catch (_) {}
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    for (final client in _activeClients.values) {
      client.close();
    }
    unawaited(_persistNow());
    super.dispose();
  }
}

final DownloadsController downloadsController = DownloadsController();
