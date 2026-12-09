import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalAiModelDefinition {
  const LocalAiModelDefinition({
    required this.id,
    required this.name,
    required this.publisher,
    required this.parameters,
    required this.quantization,
    required this.sizeLabel,
    required this.downloadUrl,
    required this.fileName,
    required this.iconUrl,
    required this.description,
    this.chatTemplate = 'chatml',
  });

  final String id;
  final String name;
  final String publisher;
  final String parameters;
  final String quantization;
  final String sizeLabel;
  final String downloadUrl;
  final String fileName;
  final String iconUrl;
  final String description;
  final String chatTemplate;
}

/// Model weights are downloaded only after the user asks for them and are
/// stored in the private application-support directory (never in Downloads).
class LocalAiModelsService {
  LocalAiModelsService._();

  static const String _selectedKey = 'browseit_local_ai_selected_model';
  static final ValueNotifier<String?> activeModelId = ValueNotifier<String?>(null);
  static const MethodChannel _memoryChannel = MethodChannel('looply/device_memory');

  static const List<LocalAiModelDefinition> catalog = <LocalAiModelDefinition>[
    LocalAiModelDefinition(
      id: 'qwen2_5_05b',
      name: 'Qwen 2.5 Instruct',
      publisher: 'Qwen',
      parameters: '0.5B',
      quantization: 'Q4_0',
      sizeLabel: '≈ 429 MB',
      downloadUrl: 'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_0.gguf',
      fileName: 'qwen2.5-0.5b-instruct-q4_0.gguf',
      iconUrl: 'https://cdn-avatars.huggingface.co/v1/production/uploads/6215ca5692c0ecfba9186921/hrRM50-6XcdWgg2AKpENG.jpeg',
      description: 'Modelo compacto para conversas, perguntas e escrita, com execução local.',
    ),
    LocalAiModelDefinition(
      id: 'qwen3_06b',
      name: 'Qwen3 Instruct',
      publisher: 'Qwen',
      parameters: '0.6B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 484 MB',
      downloadUrl: 'https://huggingface.co/tensorblock/Qwen_Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf',
      fileName: 'Qwen3-0.6B-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo compacto para perguntas, resumo, escrita e conversas. Usa o formato ChatML e funciona com o motor llama.cpp.',
    ),
    LocalAiModelDefinition(
      id: 'smollm2_17b',
      name: 'SmolLM2 1.7B Instruct',
      publisher: 'Hugging Face',
      parameters: '1.7B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 1.06 GB',
      downloadUrl: 'https://huggingface.co/tensorblock/SmolLM2-1.7B-Instruct-GGUF/resolve/main/SmolLM2-1.7B-Instruct-Q4_K_M.gguf',
      fileName: 'SmolLM2-1.7B-Instruct-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo de maior dimensão para respostas mais elaboradas, escrita e tarefas de linguagem. Requer mais memória disponível.',
    ),
    LocalAiModelDefinition(
      id: 'smollm2_360m',
      name: 'SmolLM2 360M Instruct',
      publisher: 'Hugging Face',
      parameters: '360M',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 258 MB',
      downloadUrl: 'https://huggingface.co/Andreevai/SmolLM2-360M-Instruct-GGUF/resolve/main/SmolLM2-360M-Instruct-Q4_K_M.gguf',
      fileName: 'SmolLM2-360M-Instruct-Q4_K_M.gguf',
      iconUrl: 'https://cdn-avatars.huggingface.co/v1/production/uploads/651e96991b97c9f33d26bde6/e4VK7uW5sTeCYupD0s_ob.png',
      description: 'Modelo muito leve, pensado para tarefas simples em equipamentos modestos.',
    ),
    LocalAiModelDefinition(
      id: 'tinyllama_11b',
      name: 'TinyLlama Chat',
      publisher: 'mradermacher',
      parameters: '1.1B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 668 MB',
      downloadUrl: 'https://huggingface.co/mradermacher/TinyLlama-1.1B-GGUF/resolve/main/TinyLlama-1.1B.Q4_K_M.gguf',
      fileName: 'TinyLlama-1.1B.Q4_K_M.gguf',
      iconUrl: '',
      description: 'Assistente compacto para conversas e pedidos simples. Foi pensado para funcionar com menos memória do que modelos maiores.',
      chatTemplate: 'llama2',
    ),
    LocalAiModelDefinition(
      id: 'qwen25_15b',
      name: 'Qwen 2.5 Instruct',
      publisher: 'Qwen',
      parameters: '1.5B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 986 MB',
      downloadUrl: 'https://huggingface.co/second-state/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/Qwen2.5-1.5B-Instruct-Q4_K_M.gguf',
      fileName: 'Qwen2.5-1.5B-Instruct-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo multilingue para conversas, resumo e escrita, com suporte a vários idiomas incluindo português.',
    ),
    LocalAiModelDefinition(
      id: 'gemma2_2b',
      name: 'Gemma 2 Instruct',
      publisher: 'Google',
      parameters: '2B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 1.71 GB',
      downloadUrl: 'https://huggingface.co/tgsc/gemma-2-2b-it-GGUF/resolve/main/gemma-2-2b-it-Q4_K_M.gguf',
      fileName: 'gemma-2-2b-it-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo de instruções com mais capacidade para redação, explicações e tarefas de linguagem. Requer mais armazenamento e memória.',
      chatTemplate: 'gemma',
    ),
  ];

  static LlamaController? _controller;
  static String? _loadedModelId;
  static bool _selectedRestored = false;
  static bool _generating = false;
  static bool _cancelRequested = false;
  static Completer<void>? _generationDone;

  static const int _mb = 1024 * 1024;

  // Limites conservadores: o tamanho do GGUF não representa toda a RAM
  // necessária durante a inferência. O contexto e o runtime também ocupam memória.
  static int _minimumFreeRamBytes(String id) => switch (id) {
        'smollm2_360m' => 560 * _mb,
        'qwen2_5_05b' => 900 * _mb,
        'qwen3_06b' => 1050 * _mb,
        'tinyllama_11b' => 1450 * _mb,
        'smollm2_17b' => 1900 * _mb,
        'qwen25_15b' => 1900 * _mb,
        'gemma2_2b' => 2400 * _mb,
        _ => 1200 * _mb,
      };

  static int _minimumTotalRamBytes(String id) => switch (id) {
        'smollm2_360m' => 2 * 1024 * _mb,
        'qwen2_5_05b' || 'qwen3_06b' => 3 * 1024 * _mb,
        'tinyllama_11b' => 4 * 1024 * _mb,
        'smollm2_17b' || 'qwen25_15b' => 6 * 1024 * _mb,
        'gemma2_2b' => 8 * 1024 * _mb,
        _ => 4 * 1024 * _mb,
      };

  static Future<Map<String, Object>> _readAndroidMemory() async {
    try {
      final values = await _memoryChannel.invokeMapMethod<String, Object>('read');
      if (values == null) throw StateError('O Android não devolveu os dados de memória.');
      final available = values['availableBytes'];
      final total = values['totalBytes'];
      if (available is! num || total is! num) {
        throw StateError('Os dados de memória recebidos do Android são inválidos.');
      }
      return <String, Object>{
        'availableBytes': available.toInt(),
        'totalBytes': total.toInt(),
        'lowMemory': values['lowMemory'] == true,
      };
    } on PlatformException catch (error) {
      throw StateError(error.message ?? 'Não foi possível consultar a memória do telemóvel.');
    } on MissingPluginException {
      throw StateError('O módulo de memória do BrowseIt não está disponível nesta versão. Recompila a aplicação.');
    }
  }

  static Future<Directory> _modelsDirectory() async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}${Platform.pathSeparator}ai_models');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  static Future<File> modelFile(LocalAiModelDefinition model) async {
    final directory = await _modelsDirectory();
    return File('${directory.path}${Platform.pathSeparator}${model.fileName}');
  }

  static LocalAiModelDefinition? definition(String id) {
    for (final item in catalog) {
      if (item.id == id) return item;
    }
    return null;
  }

  static Future<bool> isDownloaded(String id) async {
    final model = definition(id);
    if (model == null) return false;
    final file = await modelFile(model);
    return _isValidGguf(file);
  }

  static Future<Map<String, bool>> installedModels() async {
    final result = <String, bool>{};
    for (final model in catalog) {
      result[model.id] = await isDownloaded(model.id);
    }
    return result;
  }

  static Future<void> restoreSelected() async {
    if (_selectedRestored) return;
    _selectedRestored = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      final id = preferences.getString(_selectedKey);
      if (id != null && await isDownloaded(id)) {
        activeModelId.value = id;
      }
    } catch (_) {
      activeModelId.value = null;
    }
  }

  static Future<void> setActiveModel(String id) async {
    if (!await isDownloaded(id)) {
      throw StateError('Descarrega este modelo antes de o selecionar.');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_selectedKey, id);
    activeModelId.value = id;
  }

  static Future<void> clearActiveModel() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_selectedKey);
    activeModelId.value = null;
    await _disposeController();
  }

  static Future<bool> _isValidGguf(File file) async {
    if (!await file.exists()) return false;
    try {
      if (await file.length() < 32 * 1024 * 1024) return false;
      final handle = await file.open(mode: FileMode.read);
      try {
        final header = await handle.read(4);
        return header.length == 4 &&
            header[0] == 0x47 && // G
            header[1] == 0x47 && // G
            header[2] == 0x55 && // U
            header[3] == 0x46;   // F
      } finally {
        await handle.close();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<void> download(
    String id, {
    required void Function(double progress) onProgress,
  }) async {
    final model = definition(id);
    if (model == null) throw ArgumentError('Modelo desconhecido.');
    final target = await modelFile(model);
    if (await _isValidGguf(target)) {
      onProgress(1);
      return;
    }
    if (await target.exists()) await target.delete();

    final partial = File('${target.path}.part');
    if (await partial.exists()) await partial.delete();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(model.downloadUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'BrowseIt/1.0 (Android; local models)');
      request.followRedirects = true;
      final response = await request.close().timeout(const Duration(minutes: 3));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Falha ao descarregar o modelo (HTTP ${response.statusCode}).');
      }
      final expected = response.contentLength;
      var received = 0;
      sink = partial.openWrite();
      await for (final chunk in response.timeout(const Duration(minutes: 3))) {
        sink.add(chunk);
        received += chunk.length;
        if (expected > 0) onProgress((received / expected).clamp(0.0, 1.0).toDouble());
      }
      await sink.flush();
      await sink.close();
      sink = null;
      final actualLength = await partial.length();
      if (actualLength < 32 * 1024 * 1024 || !await _isValidGguf(partial)) {
        throw const FileSystemException('O ficheiro recebido não é um modelo GGUF válido. Verifica a ligação e tenta novamente.');
      }
      if (await target.exists()) await target.delete();
      await partial.rename(target.path);
      onProgress(1);
    } catch (_) {
      try {
        await sink?.close();
        if (await partial.exists()) await partial.delete();
      } catch (_) {}
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> delete(String id) async {
    final model = definition(id);
    if (model == null) return;
    if (_loadedModelId == id || activeModelId.value == id) {
      await _disposeController();
    }
    final file = await modelFile(model);
    if (await file.exists()) await file.delete();
    if (activeModelId.value == id) await clearActiveModel();
  }

  static Future<String> generate(
    String prompt, {
    required void Function(String token) onToken,
  }) async {
    if (_generating) {
      throw StateError('Já existe uma resposta local em execução. Aguarda que termine.');
    }

    final generationDone = Completer<void>();
    _generationDone = generationDone;
    _generating = true;
    _cancelRequested = false;

    try {
      if (!Platform.isAndroid) {
        throw UnsupportedError('A execução local de modelos está disponível apenas no Android.');
      }
      await restoreSelected();
      final id = activeModelId.value;
      if (id == null) {
        throw StateError('Ainda não selecionaste um modelo local. Abre Modelos de IA, descarrega um modelo e seleciona-o.');
      }
      final model = definition(id);
      if (model == null || !await isDownloaded(id)) {
        throw StateError('O modelo selecionado já não está instalado. Abre Modelos de IA para o descarregar novamente.');
      }
      if (_cancelRequested) throw StateError('Geração cancelada.');

      if (_controller == null || _loadedModelId != id) {
        await _disposeController();
        if (_cancelRequested) throw StateError('Geração cancelada.');

        final file = await modelFile(model);
        if (!await _isValidGguf(file)) {
          throw StateError('O ficheiro do modelo está incompleto ou inválido. Apaga-o e descarrega-o novamente.');
        }

        final controller = LlamaController();
        try {
          // Query ActivityManager directly. The model runs on CPU, so creating
          // a Vulkan context merely to inspect RAM is unnecessary on low-end phones.
          final memory = await _readAndroidMemory();
          final freeRam = memory['availableBytes'] as int;
          final totalRam = memory['totalBytes'] as int;
          final lowMemory = memory['lowMemory'] as bool;
          final requiredFree = _minimumFreeRamBytes(id);
          final requiredTotal = _minimumTotalRamBytes(id);

          if (lowMemory) {
            throw StateError('O Android está em modo de pouca memória. Fecha outras aplicações e tenta novamente.');
          }
          if (totalRam <= 0 || freeRam < 0) {
            throw StateError('Não foi possível confirmar a memória disponível. Para proteger o telemóvel, o modelo não será iniciado.');
          }
          if (totalRam < requiredTotal) {
            throw StateError(
              'Este modelo exige mais memória do que o telemóvel disponibiliza. Escolhe SmolLM2 360M.',
            );
          }
          if (freeRam < requiredFree) {
            final availableMb = (freeRam / _mb).floor();
            final requiredMb = (requiredFree / _mb).ceil();
            throw StateError(
              'Memória livre insuficiente ($availableMb MB disponíveis; $requiredMb MB recomendados). Fecha outras aplicações ou seleciona SmolLM2 360M.',
            );
          }
          if (_cancelRequested) throw StateError('Geração cancelada.');

          // CPU-only, one thread on devices with less headroom and a small
          // context window to reduce native allocations and Android OOM risk.
          final threadCount = freeRam >= 1800 * _mb ? 2 : 1;
          final context = id == 'smollm2_360m' ? 512 : 768;
          await controller.loadModel(
            modelPath: file.path,
            threads: threadCount,
            contextSize: context,
            gpuLayers: 0,
          );
          if (_cancelRequested) {
            await controller.dispose();
            throw StateError('Geração cancelada.');
          }
          _controller = controller;
          _loadedModelId = id;
        } catch (_) {
          try { await controller.dispose(); } catch (_) {}
          rethrow;
        }
      }

      if (_cancelRequested) throw StateError('Geração cancelada.');
      final controller = _controller;
      if (controller == null) {
        throw StateError('Não foi possível iniciar o motor local. Fecha e volta a abrir o ecrã de IA.');
      }

      final answer = StringBuffer();
      final stream = controller.generateChat(
        messages: <ChatMessage>[
          ChatMessage(role: 'system', content: 'És o assistente local do BrowseIt. Responde em português claro, de forma útil e honesta. Quando não souberes, admite a incerteza.'),
          ChatMessage(role: 'user', content: prompt),
        ],
        template: model.chatTemplate,
        temperature: 0.6,
        maxTokens: 128,
      );
      await for (final token in stream) {
        if (_cancelRequested) break;
        answer.write(token);
        onToken(token);
      }
      if (_cancelRequested) throw StateError('Geração cancelada.');
      final result = answer.toString().trim();
      if (result.isEmpty) throw StateError('O modelo terminou sem gerar uma resposta.');
      return result;
    } catch (_) {
      await _disposeController();
      rethrow;
    } finally {
      _generating = false;
      if (!generationDone.isCompleted) generationDone.complete();
      if (identical(_generationDone, generationDone)) _generationDone = null;
    }
  }

  /// Stops the current inference. Set [unload] when leaving the AI screen so
  /// model weights are released instead of remaining resident in phone RAM.
  static Future<void> stopGeneration({bool unload = false}) async {
    _cancelRequested = true;
    final controller = _controller;
    if (controller != null && _generating) {
      try {
        await controller.stop().timeout(const Duration(seconds: 8));
      } catch (_) {
        // The native stream may already have completed.
      }
    }

    final done = _generationDone;
    if (_generating && done != null) {
      try {
        await done.future.timeout(const Duration(seconds: 12));
      } catch (_) {
        // Do not hold navigation indefinitely if native inference is unresponsive.
      }
    }

    if (unload && !_generating) await _disposeController();
  }

  static Future<void> _disposeController() async {
    final current = _controller;
    _controller = null;
    _loadedModelId = null;
    if (current != null) {
      if (current.isGenerating) {
        try { await current.stop(); } catch (_) {}
      }
      try {
        await current.dispose();
      } catch (_) {}
    }
  }
}
