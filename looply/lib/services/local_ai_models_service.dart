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
    required this.origin,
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
  /// Slug used to resolve the brand icon shown in the details modal
  /// (e.g. 'huggingface', 'google', 'qwen', 'mistral'). This reflects where
  /// the model weights come from, independently of the inference engine icon
  /// shown in the model list (resolved by `_modelBrand` from `id`).
  final String origin;
  final String parameters;
  final String quantization;
  final String sizeLabel;
  final String downloadUrl;
  final String fileName;
  final String iconUrl;
  final String description;
  final String chatTemplate;
}

/// Downloaded GGUF models live in the private application-support directory.
/// Inference is serialized and the context size is selected from Android's
/// available RAM to avoid forcing a 10k context onto low-memory phones.
class LocalAiModelsService {
  LocalAiModelsService._();

  static const String _selectedKey = 'browseit_local_ai_selected_model';
  static const int maximumContextTokens = 10240;
  static const double _samplingTemperature = 0.35;
  static final ValueNotifier<String?> activeModelId = ValueNotifier<String?>(null);
  static const MethodChannel _memoryChannel = MethodChannel('looply/device_memory');

  static const List<LocalAiModelDefinition> catalog = <LocalAiModelDefinition>[
    LocalAiModelDefinition(
      id: 'qwen2_5_05b',
      name: 'Qwen 2.5 Instruct',
      publisher: 'Qwen',
      origin: 'qwen',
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
      origin: 'qwen',
      parameters: '0.6B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 484 MB',
      downloadUrl: 'https://huggingface.co/tensorblock/Qwen_Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf',
      fileName: 'Qwen3-0.6B-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo compacto para perguntas, resumo, escrita e conversas. Usa ChatML e o motor llama.cpp.',
    ),
    LocalAiModelDefinition(
      id: 'smollm2_17b',
      name: 'SmolLM2 1.7B Instruct',
      publisher: 'Hugging Face',
      origin: 'huggingface',
      parameters: '1.7B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 1.06 GB',
      downloadUrl: 'https://huggingface.co/tensorblock/SmolLM2-1.7B-Instruct-GGUF/resolve/main/SmolLM2-1.7B-Instruct-Q4_K_M.gguf',
      fileName: 'SmolLM2-1.7B-Instruct-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo de maior dimensão para respostas mais elaboradas. Requer mais memória.',
    ),
    LocalAiModelDefinition(
      id: 'smollm2_360m',
      name: 'SmolLM2 360M Instruct',
      publisher: 'Hugging Face',
      origin: 'huggingface',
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
      origin: 'huggingface',
      parameters: '1.1B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 668 MB',
      downloadUrl: 'https://huggingface.co/mradermacher/TinyLlama-1.1B-GGUF/resolve/main/TinyLlama-1.1B.Q4_K_M.gguf',
      fileName: 'TinyLlama-1.1B.Q4_K_M.gguf',
      iconUrl: '',
      description: 'Assistente compacto para conversas e pedidos simples.',
      chatTemplate: 'llama2',
    ),
    LocalAiModelDefinition(
      id: 'qwen25_15b',
      name: 'Qwen 2.5 Instruct',
      publisher: 'Qwen',
      origin: 'qwen',
      parameters: '1.5B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 986 MB',
      downloadUrl: 'https://huggingface.co/second-state/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/Qwen2.5-1.5B-Instruct-Q4_K_M.gguf',
      fileName: 'Qwen2.5-1.5B-Instruct-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo multilingue para conversas, resumo e escrita.',
    ),
    LocalAiModelDefinition(
      id: 'gemma2_2b',
      name: 'Gemma 2 Instruct',
      publisher: 'Google',
      origin: 'google',
      parameters: '2B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 1.71 GB',
      downloadUrl: 'https://huggingface.co/tgsc/gemma-2-2b-it-GGUF/resolve/main/gemma-2-2b-it-Q4_K_M.gguf',
      fileName: 'gemma-2-2b-it-Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo de instruções com maior capacidade. Requer bastante memória.',
      chatTemplate: 'gemma',
    ),
    LocalAiModelDefinition(
      id: 'mistral_7b',
      name: 'Mistral 7B Instruct',
      publisher: 'Mistral AI',
      origin: 'mistral',
      parameters: '7B',
      quantization: 'Q4_K_M',
      sizeLabel: '≈ 4.37 GB',
      downloadUrl: 'https://huggingface.co/TheBloke/Mistral-7B-Instruct-v0.2-GGUF/resolve/main/mistral-7b-instruct-v0.2.Q4_K_M.gguf',
      fileName: 'mistral-7b-instruct-v0.2.Q4_K_M.gguf',
      iconUrl: '',
      description: 'Modelo da Mistral AI para conversas e tarefas gerais. Requer um aparelho com bastante memória livre.',
      chatTemplate: 'mistral',
    ),
  ];

  static LlamaController? _controller;
  static String? _loadedModelId;
  static int _loadedContextSize = 0;
  static bool _selectedRestored = false;
  static bool _generating = false;
  static bool _cancelRequested = false;
  static bool get isGenerating => _generating;
  /// Hardware and generation settings for the last inference, copied into
  /// error reports without recording the user's prompt or conversation.
  static Map<String, Object?> lastGenerationInfo = <String, Object?>{};
  static Completer<void>? _generationDone;
  static Future<void>? _disposeInFlight;

  static const int _mb = 1024 * 1024;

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

  static Future<bool> _isValidGguf(File file) async {
    if (!await file.exists()) return false;
    try {
      if (await file.length() < 32 * _mb) return false;
      final handle = await file.open(mode: FileMode.read);
      try {
        final header = await handle.read(4);
        return header.length == 4 && header[0] == 0x47 && header[1] == 0x47 && header[2] == 0x55 && header[3] == 0x46;
      } finally {
        await handle.close();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isDownloaded(String id) async {
    final model = definition(id);
    if (model == null) return false;
    return _isValidGguf(await modelFile(model));
  }

  static Future<Map<String, bool>> installedModels() async {
    final result = <String, bool>{};
    for (final model in catalog) {
      result[model.id] = await isDownloaded(model.id);
    }
    return result;
  }

  static Future<void> download(String id, {required void Function(double progress) onProgress}) async {
    final model = definition(id);
    if (model == null) throw StateError('Modelo desconhecido: $id');
    final file = await modelFile(model);
    final tempFile = File('${file.path}.part');

    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(model.downloadUrl));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw StateError('Falha ao descarregar o modelo (HTTP ${response.statusCode}).');
      }
      final total = response.contentLength;
      var received = 0;
      final sink = tempFile.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress(received / total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (!await _isValidGguf(tempFile)) {
        await tempFile.delete().catchError((_) => tempFile);
        throw StateError('O ficheiro descarregado não é um modelo GGUF válido.');
      }
      if (await file.exists()) await file.delete();
      await tempFile.rename(file.path);
      onProgress(1.0);
    } catch (_) {
      if (await tempFile.exists()) await tempFile.delete().catchError((_) => tempFile);
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> delete(String id) async {
    final model = definition(id);
    if (model == null) return;
    if (_loadedModelId == id) await _disposeController(allowDuringGeneration: true);
    final file = await modelFile(model);
    if (await file.exists()) await file.delete();
    if (activeModelId.value == id) {
      activeModelId.value = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_selectedKey);
    }
  }

  static Future<void> setActiveModel(String id) async {
    final model = definition(id);
    if (model == null) throw StateError('Modelo desconhecido: $id');
    if (!await isDownloaded(id)) throw StateError('Este modelo ainda não foi descarregado.');
    activeModelId.value = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedKey, id);
  }

  static Future<void> restoreSelected() async {
    if (_selectedRestored) return;
    _selectedRestored = true;
    final prefs = await SharedPreferences.getInstance();
    final storedId = prefs.getString(_selectedKey);
    if (storedId == null) return;
    if (definition(storedId) == null) return;
    if (!await isDownloaded(storedId)) return;
    activeModelId.value = storedId;
  }

  static Map<String, Object> _conservativeMemoryEstimate() => <String, Object>{
        'availableBytes': 768 * _mb,
        'totalBytes': 2 * 1024 * _mb,
        'lowMemory': false,
      };

  static Future<Map<String, Object>> _readAndroidMemory() async {
    try {
      final result = await _memoryChannel.invokeMapMethod<String, Object>('read');
      if (result == null) return _conservativeMemoryEstimate();
      final available = result['availableBytes'] as int? ?? 0;
      final total = result['totalBytes'] as int? ?? 0;
      if (available <= 0 || total <= 0) return _conservativeMemoryEstimate();
      return <String, Object>{
        'availableBytes': available,
        'totalBytes': total,
        'lowMemory': result['lowMemory'] as bool? ?? false,
      };
    } on MissingPluginException {
      return _conservativeMemoryEstimate();
    } on PlatformException {
      return _conservativeMemoryEstimate();
    }
  }

  static int _minimumFreeRamBytes(String id) => switch (id) {
        'smollm2_360m' => 320 * _mb,
        'qwen2_5_05b' => 450 * _mb,
        'qwen3_06b' => 560 * _mb,
        'tinyllama_11b' => 680 * _mb,
        'smollm2_17b' => 950 * _mb,
        'qwen25_15b' => 950 * _mb,
        'gemma2_2b' => 1500 * _mb,
        'mistral_7b' => 3800 * _mb,
        _ => 600 * _mb,
      };

  static int _minimumTotalRamBytes(String id) => switch (id) {
        'smollm2_360m' || 'qwen2_5_05b' => 1536 * _mb,
        'qwen3_06b' || 'tinyllama_11b' => 2 * 1024 * _mb,
        'smollm2_17b' || 'qwen25_15b' => 3584 * _mb,
        'gemma2_2b' => 4 * 1024 * _mb,
        'mistral_7b' => 7 * 1024 * _mb,
        _ => 2 * 1024 * _mb,
      };

  static Future<String?> _findCompatibleDownloadedModel({
    required String excludedId,
    required int availableBytes,
    required int totalBytes,
    required bool lowMemory,
  }) async {
    if (lowMemory) return null;
    final installed = await installedModels();
    const preference = <String>[
      'qwen2_5_05b',
      'smollm2_360m',
      'qwen3_06b',
      'tinyllama_11b',
      'qwen25_15b',
      'smollm2_17b',
      'gemma2_2b',
      'mistral_7b',
    ];
    for (final candidateId in preference) {
      if (candidateId == excludedId || installed[candidateId] != true) continue;
      if (totalBytes >= _minimumTotalRamBytes(candidateId) &&
          availableBytes >= _minimumFreeRamBytes(candidateId)) {
        return candidateId;
      }
    }
    return null;
  }

  /// Uses the largest stable context that the current device can reasonably
  /// hold. 10,240 tokens are enabled only on devices with substantial headroom.
  static int _contextForMemory(int freeBytes, int totalBytes) {
    // Evita reservar um KV cache demasiado grande em aparelhos de entrada.
    // O contexto de 10k continua disponível em dispositivos com RAM real suficiente.
    if (totalBytes >= 12 * 1024 * _mb && freeBytes >= 6500 * _mb) return 10240;
    if (totalBytes >= 10 * 1024 * _mb && freeBytes >= 5200 * _mb) return 8192;
    if (totalBytes >= 8 * 1024 * _mb && freeBytes >= 4200 * _mb) return 6144;
    if (totalBytes >= 6 * 1024 * _mb && freeBytes >= 3100 * _mb) return 4096;
    if (totalBytes >= 4 * 1024 * _mb && freeBytes >= 2200 * _mb) return 3072;
    if (freeBytes >= 1500 * _mb) return 2048;
    return 1024;
  }

  static int _maximumContextForModel(String id) => switch (id) {
        // The model's native training window is a hard ceiling, even when the
        // phone has enough RAM for a larger KV cache.
        'tinyllama_11b' => 2048,
        // Keep the tiny model on a smaller KV cache. A long context adds
        // prefill latency disproportionate to a 360M parameter model.
        'smollm2_360m' => 4096,
        'smollm2_17b' || 'gemma2_2b' => 8192,
        'mistral_7b' => 8192,
        _ => maximumContextTokens,
      };

  static int _outputForContext(int contextSize) {
    // Reserve a compact reply budget. Long generation caps were causing
    // needlessly extended answers and slow decoding on mobile GPUs.
    if (contextSize >= 4096) return 384;
    if (contextSize >= 2048) return 256;
    return 160;
  }

  static int _threadCount(int freeBytes) {
    final desired = freeBytes >= 4200 * _mb ? 6 : freeBytes >= 2600 * _mb ? 4 : freeBytes >= 1300 * _mb ? 2 : 1;
    final cores = Platform.numberOfProcessors.clamp(1, 6).toInt();
    return desired.clamp(1, cores).toInt();
  }

  static int _threadCountForModel(String modelId, int freeBytes) {
    final availableThreads = _threadCount(freeBytes);
    // SmolLM2 360M is small enough to run efficiently on CPU. Limiting it to
    // two cores avoids Vulkan/driver overhead and CPU oversubscription on
    // entry-level phones, both of which can delay the first token.
    if (modelId == 'smollm2_360m') return availableThreads.clamp(1, 2).toInt();
    return availableThreads;
  }

  /// Shorter output budgets reduce long waits on low-memory Android devices.
  static int _generationLimitForMemory(int freeBytes) {
    if (freeBytes < 1100 * _mb) return 64;
    if (freeBytes < 1600 * _mb) return 80;
    if (freeBytes < 2400 * _mb) return 96;
    return 128;
  }

  static bool _isQuickPrompt(String prompt) {
    final value = prompt.trim();
    if (value.length > 180) return false;
    final words = value.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
    if (words > 26) return false;
    return !RegExp(r'\b(explique|explica|detalhe|detalha|desenvolva|desenvolve|crie|criar|escreva|escrever|compare|comparar|analise|analisar|resuma|resumir|passo a passo|completo|completa)\b', caseSensitive: false).hasMatch(value);
  }

  /// Use only the Vulkan layer count recommended by the plugin's hardware
  /// probe. This avoids forcing unsupported GPUs or unstable driver paths.
  static int _gpuLayersForMemory(
    GpuInfo gpu, {
    required int freeBytes,
    required int totalBytes,
  }) {
    if (!gpu.vulkanSupported || gpu.recommendedGpuLayers <= 0) return 0;
    final probedFree = gpu.freeRamBytes > 0 && gpu.freeRamBytes < freeBytes
        ? gpu.freeRamBytes
        : freeBytes;
    if (totalBytes < 1024 * _mb || probedFree < 512 * _mb) return 0;

    final recommended = gpu.recommendedGpuLayers.clamp(1, 99).toInt();
    // Vulkan is used whenever the device reports support. On tighter devices,
    // only a small number of layers are offloaded; a failed allocation still
    // falls back to CPU instead of crashing the chat.
    if (totalBytes < 2048 * _mb || probedFree < 1024 * _mb) return recommended.clamp(1, 8).toInt();
    if (probedFree < 2 * 1024 * _mb) return recommended.clamp(1, 24).toInt();
    if (probedFree < 3 * 1024 * _mb) return recommended.clamp(1, 48).toInt();
    return recommended;
  }

  static List<ChatMessage> _makeMessages({
    required String prompt,
    required List<Map<String, String>> conversation,
    required int contextSize,
  }) {
    // Reserve roughly a quarter of the context for the model's own reply and
    // keep the most recent turns, trimming older history first if needed.
    final reserved = (_outputForContext(contextSize) + 256).clamp(256, contextSize - 256);
    final budget = (contextSize - reserved).clamp(256, contextSize);
    var approxChars = 0;
    final messages = <ChatMessage>[
      ChatMessage(
        role: 'system',
        content: 'És o assistente do BrowseIt. Responde exclusivamente ao pedido atual e usa o histórico apenas quando for relevante. Não inventes factos, fontes, intenções nem detalhes ausentes. Não mudes de assunto, não repitas a pergunta e não acrescentes introduções, conclusões, avisos ou sugestões que não foram pedidos. Responde no idioma da mensagem; por padrão, português. Para perguntas simples, usa uma ou duas frases curtas. Para tarefas complexas, organiza apenas os passos necessários. Quando não souberes, diz claramente que não sabes.',
      ),
    ];
    final history = <ChatMessage>[];
    for (final turn in conversation.reversed) {
      final role = turn['role'] ?? 'user';
      final content = turn['content'] ?? '';
      if (content.isEmpty) continue;
      final cost = content.length ~/ 3;
      if (approxChars + cost > budget) break;
      approxChars += cost;
      history.insert(0, ChatMessage(role: role, content: content));
    }
    messages.addAll(history);
    final safePrompt = prompt.trim();
    messages.add(ChatMessage(role: 'user', content: safePrompt));
    return messages;
  }

  static Future<String> generate(
    String prompt, {
    required void Function(String token) onToken,
    List<Map<String, String>> conversation = const <Map<String, String>>[],
  }) async {
    // Reserve the generation slot synchronously, before the first await.
    // Without this ordering two rapid taps can both pass the _generating check
    // while waiting for a previous controller disposal and start two native
    // llama.cpp generations at the same time.
    if (_generating) throw StateError('Já existe uma resposta local em execução. Aguarda que termine.');
    final generationDone = Completer<void>();
    _generationDone = generationDone;
    _generating = true;
    _cancelRequested = false;
    lastGenerationInfo = <String, Object?>{};

    try {
      final pendingDispose = _disposeInFlight;
      if (pendingDispose != null) await pendingDispose;
      if (_cancelRequested) throw StateError('Geração cancelada.');
      if (!Platform.isAndroid) throw UnsupportedError('A execução local de modelos está disponível apenas no Android.');
      await restoreSelected();
      var id = activeModelId.value;
      if (id == null) throw StateError('Ainda não selecionaste um modelo local. Abre Modelos de IA, descarrega um modelo e seleciona-o.');
      final selectedModel = definition(id);
      if (selectedModel == null || !await isDownloaded(id)) {
        throw StateError('O modelo selecionado está incompleto ou não está instalado. Descarrega-o novamente.');
      }
      var model = selectedModel;
      if (_cancelRequested) throw StateError('Geração cancelada.');

      var memory = await _readAndroidMemory();
      var freeRam = memory['availableBytes'] as int;
      var totalRam = memory['totalBytes'] as int;
      var lowMemory = memory['lowMemory'] as bool;
      var modelAlreadyLoaded = _controller != null && _loadedModelId == id;
      var minimumFreeRam = modelAlreadyLoaded
          ? (_minimumFreeRamBytes(id) ~/ 2).clamp(256 * _mb, 1024 * _mb).toInt()
          : _minimumFreeRamBytes(id);

      if (lowMemory || totalRam < _minimumTotalRamBytes(id) || freeRam < minimumFreeRam) {
        // Libertar o modelo atual antes de medir a RAM novamente. Quando existe
        // um modelo compacto já descarregado, o BrowseIt muda automaticamente
        // para ele em vez de transformar uma falha técnica numa resposta da IA.
        await _disposeController(allowDuringGeneration: true);
        memory = await _readAndroidMemory();
        freeRam = memory['availableBytes'] as int;
        totalRam = memory['totalBytes'] as int;
        lowMemory = memory['lowMemory'] as bool;
        final fallbackId = await _findCompatibleDownloadedModel(
          excludedId: id,
          availableBytes: freeRam,
          totalBytes: totalRam,
          lowMemory: lowMemory,
        );
        if (fallbackId == null) {
          throw StateError(
            'Este modelo é demasiado pesado para os recursos disponíveis. Em Modelos de IA, descarrega e seleciona Qwen 2.5 Instruct 0.5B ou SmolLM2 360M.',
          );
        }
        id = fallbackId;
        model = definition(id)!;
        activeModelId.value = id;
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(_selectedKey, id);
        modelAlreadyLoaded = false;
        minimumFreeRam = _minimumFreeRamBytes(id);
        if (lowMemory || totalRam < _minimumTotalRamBytes(id) || freeRam < minimumFreeRam) {
          throw StateError('O modelo compacto ainda não dispõe de memória suficiente. Fecha aplicações e tenta novamente.');
        }
      }

      // Reuse the context already allocated for this conversation while the
      // model remains loaded. This avoids costly reinitialization between turns.
      final contextSize = (modelAlreadyLoaded
              ? _loadedContextSize
              : _contextForMemory(freeRam, totalRam))
          .clamp(1024, _maximumContextForModel(id))
          .toInt();
      final quickRequest = _isQuickPrompt(prompt);
      final memoryLimit = _generationLimitForMemory(freeRam);
      final generationLimit = quickRequest ? memoryLimit.clamp(32, 48).toInt() : memoryLimit;
      lastGenerationInfo = <String, Object?>{
        'modelId': id,
        'freeRamMb': freeRam ~/ _mb,
        'totalRamMb': totalRam ~/ _mb,
        'contextTokens': contextSize,
        'threads': _threadCountForModel(id, freeRam),
        'gpuLayers': modelAlreadyLoaded ? 'reused-loaded-model' : 'probing',
        'maxTokens': generationLimit,
        'temperature': _samplingTemperature,
        'promptCharacters': prompt.length,
        'conversationTurns': conversation.length,
        'quickPrompt': quickRequest,
      };
      if (_controller == null || _loadedModelId != id || _loadedContextSize != contextSize) {
        await _disposeController(allowDuringGeneration: true);
        if (_cancelRequested) throw StateError('Geração cancelada.');
        final file = await modelFile(model);
        if (!await _isValidGguf(file)) throw StateError('O ficheiro do modelo está incompleto ou inválido. Apaga-o e descarrega-o novamente.');
        var controller = LlamaController();
        GpuInfo? gpuInfo;
        try {
          gpuInfo = await controller.detectGpu();
        } catch (_) {
          // A falha de deteção Vulkan não impede a execução por CPU.
        }
        final gpuLayers = id == 'smollm2_360m' || gpuInfo == null
            ? 0
            : _gpuLayersForMemory(
                gpuInfo,
                freeBytes: freeRam,
                totalBytes: totalRam,
              );
        lastGenerationInfo = <String, Object?>{
          'modelId': id,
          'freeRamMb': freeRam ~/ _mb,
          'totalRamMb': totalRam ~/ _mb,
          'contextTokens': contextSize,
          'threads': _threadCountForModel(id, freeRam),
          'gpuLayers': gpuLayers,
          'maxTokens': generationLimit,
          'temperature': _samplingTemperature,
        };
        try {
          try {
            await controller.loadModel(
              modelPath: file.path,
              threads: _threadCountForModel(id, freeRam),
              contextSize: contextSize,
              gpuLayers: gpuLayers,
            );
          } catch (gpuError) {
            if (gpuLayers == 0) rethrow;
            // Alguns drivers suportam Vulkan, mas falham ao alocar um modelo.
            // Recria o controlador em CPU para manter a IA funcional.
            try { await controller.dispose(); } catch (_) {}
            controller = LlamaController();
            try {
              await controller.loadModel(
                modelPath: file.path,
                threads: _threadCountForModel(id, freeRam),
                contextSize: contextSize,
                gpuLayers: 0,
              );
            } catch (cpuError) {
              try { await controller.dispose(); } catch (_) {}
              throw StateError('A GPU falhou ($gpuError) e o fallback de CPU também falhou ($cpuError).');
            }
          }
          if (_cancelRequested) {
            await controller.dispose();
            throw StateError('Geração cancelada.');
          }
          _controller = controller;
          _loadedModelId = id;
          _loadedContextSize = contextSize;
        } catch (error) {
          try { await controller.dispose(); } catch (_) {}
          final diagnostic = error.toString().toLowerCase();
          if (diagnostic.contains('out of memory') ||
              diagnostic.contains('allocation failed') ||
              diagnostic.contains('cannot allocate memory')) {
            throw StateError('O modelo não conseguiu iniciar neste momento. Seleciona um modelo mais leve em Modelos de IA.');
          }
          rethrow;
        }
      }

      if (_cancelRequested) throw StateError('Geração cancelada.');
      final controller = _controller;
      if (controller == null) throw StateError('Não foi possível iniciar o motor local. Tenta novamente.');
      final answer = StringBuffer();
      var messages = _makeMessages(prompt: prompt, conversation: conversation, contextSize: contextSize);
      var pass = 0;
      while (true) {
        final segment = StringBuffer();
        var emittedChunks = 0;
        final stream = controller.generateChat(
          messages: messages,
          template: model.chatTemplate,
          temperature: _samplingTemperature,
          maxTokens: pass == 0 ? generationLimit : generationLimit.clamp(128, 256).toInt(),
        );
        // O primeiro token inclui o prefill do contexto e pode demorar muito
        // mais que os tokens seguintes em telemóveis de entrada. Usa uma
        // janela própria para o primeiro token e um limite menor entre tokens.
        // StreamIterator permite distinguir as duas fases sem reiniciar o timer
        // total de espera em cada emissão.
        final firstTokenTimeout = id == 'smollm2_360m'
            ? const Duration(seconds: 120)
            : const Duration(seconds: 90);
        final tokenIdleTimeout = id == 'smollm2_360m'
            ? const Duration(seconds: 120)
            : const Duration(seconds: 75);
        final iterator = StreamIterator<String>(stream);
        try {
          bool hasToken;
          try {
            hasToken = await iterator.moveNext().timeout(firstTokenTimeout);
          } on TimeoutException {
            if (_cancelRequested) {
              hasToken = false;
            } else {
              throw TimeoutException(
                'O modelo não produziu o primeiro token após ${firstTokenTimeout.inSeconds} segundos. Isto pode acontecer durante o carregamento ou o prefill; tenta uma pergunta mais curta ou um modelo mais leve.',
              );
            }
          }

          while (hasToken && !_cancelRequested) {
            final token = iterator.current;
            segment.write(token);
            answer.write(token);
            emittedChunks++;
            try {
              onToken(token);
            } catch (_) {
              // Um erro de renderização da interface não deve matar a inferência.
            }

            try {
              hasToken = await iterator.moveNext().timeout(tokenIdleTimeout);
            } on TimeoutException {
              if (_cancelRequested) {
                hasToken = false;
              } else {
                throw TimeoutException(
                  'O modelo parou de produzir tokens durante ${tokenIdleTimeout.inSeconds} segundos. A geração foi interrompida para libertar recursos; tenta uma pergunta mais curta.',
                );
              }
            }
          }
        } finally {
          try {
            await iterator.cancel();
          } catch (_) {}
        }
        if (_cancelRequested) break;

        // llama.cpp ends a stream when maxTokens is reached. On devices with
        // an 8k+ context, continue once when the first pass appears capped.
        // Short answers are never delayed by this fallback.
        final likelyCapped = emittedChunks >= generationLimit - 2;
        final canContinue = !quickRequest && freeRam >= 4 * 1024 * _mb && contextSize >= 8192;
        if (pass == 0 && canContinue && likelyCapped && segment.isNotEmpty) {
          messages = <ChatMessage>[
            ...messages,
            ChatMessage(role: 'assistant', content: segment.toString()),
            ChatMessage(
              role: 'user',
              content: 'Continua a resposta exatamente do ponto onde paraste. Não repitas o que já escreveste; conclui a explicação com coerência.',
            ),
          ];
          pass++;
          continue;
        }
        break;
      }
      if (_cancelRequested) throw StateError('Geração cancelada.');
      final result = answer.toString().trim();
      if (result.isEmpty) throw StateError('O modelo terminou sem gerar uma resposta. Tenta novamente com uma pergunta mais curta.');
      return result;
    } catch (_) {
      // Cancelar para iniciar uma conversa nova não exige descarregar o GGUF.
      // Erros reais/timeout libertam o controlador por segurança.
      if (!_cancelRequested) await _disposeController(allowDuringGeneration: true);
      rethrow;
    } finally {
      _generating = false;
      if (!generationDone.isCompleted) generationDone.complete();
      if (identical(_generationDone, generationDone)) _generationDone = null;
    }
  }

  static Future<void> stopGeneration({bool unload = false}) async {
    _cancelRequested = true;
    final controller = _controller;
    if (controller != null && _generating) {
      try { await controller.stop().timeout(const Duration(seconds: 8)); } catch (_) {}
    }
    final done = _generationDone;
    if (_generating && done != null) {
      try { await done.future.timeout(const Duration(seconds: 12)); } catch (_) {}
    }
    if (unload && !_generating) await _disposeController();
  }

  static Future<void> _disposeController({bool allowDuringGeneration = false}) async {
    if (_generating && !allowDuringGeneration) {
      throw StateError('Não é seguro descarregar o modelo enquanto a IA está a gerar uma resposta.');
    }
    final activeDisposal = _disposeInFlight;
    if (activeDisposal != null) {
      await activeDisposal;
      return;
    }

    final completion = Completer<void>();
    final disposalFuture = completion.future;
    _disposeInFlight = disposalFuture;
    try {
      final current = _controller;
      if (current != null) {
        if (current.isGenerating) {
          try { await current.stop().timeout(const Duration(seconds: 8)); } catch (_) {}
        }
        try { await current.dispose().timeout(const Duration(seconds: 10)); } catch (_) {}
      }
      if (identical(_controller, current)) {
        _controller = null;
        _loadedModelId = null;
        _loadedContextSize = 0;
      }
    } finally {
      if (!completion.isCompleted) completion.complete();
      if (identical(_disposeInFlight, disposalFuture)) _disposeInFlight = null;
    }
  }
}