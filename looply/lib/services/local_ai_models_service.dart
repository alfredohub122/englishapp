import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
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
}

/// Model weights are downloaded only after the user asks for them and are
/// stored in the private application-support directory (never in Downloads).
class LocalAiModelsService {
  LocalAiModelsService._();

  static const String _selectedKey = 'browseit_local_ai_selected_model';
  static final ValueNotifier<String?> activeModelId = ValueNotifier<String?>(null);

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
      name: 'SmolLM2 Instruct',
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
      name: 'SmolLM2 Instruct',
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
    ),
  ];

  static LlamaController? _controller;
  static String? _loadedModelId;
  static bool _selectedRestored = false;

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
    return file.exists();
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

  static Future<void> download(
    String id, {
    required void Function(double progress) onProgress,
  }) async {
    final model = definition(id);
    if (model == null) throw ArgumentError('Modelo desconhecido.');
    final target = await modelFile(model);
    if (await target.exists() && await target.length() > 1024 * 1024) {
      onProgress(1);
      return;
    }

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
      if (actualLength < 32 * 1024 * 1024) {
        throw const FileSystemException('O ficheiro descarregado é demasiado pequeno para ser um modelo GGUF válido.');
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
    await restoreSelected();
    final id = activeModelId.value;
    if (id == null) throw StateError('Ainda não selecionaste um modelo local. Abre Definições > Modelos de IA.');
    final model = definition(id);
    if (model == null || !await isDownloaded(id)) {
      throw StateError('O modelo selecionado já não está instalado. Abre Modelos de IA para o descarregar novamente.');
    }

    if (_controller == null || _loadedModelId != id) {
      await _disposeController();
      final file = await modelFile(model);
      final controller = LlamaController();
      try {
        await controller.loadModel(
          modelPath: file.path,
          threads: Platform.numberOfProcessors.clamp(2, 4).toInt(),
          contextSize: 2048,
          gpuLayers: 0,
        );
        _controller = controller;
        _loadedModelId = id;
      } catch (_) {
        await controller.dispose();
        rethrow;
      }
    }

    final answer = StringBuffer();
    final chatTemplate = id.startsWith('gemma')
        ? 'gemma'
        : id.startsWith('tinyllama')
            ? 'llama2'
            : 'chatml';
    const systemPrompt = '''És o assistente local do BrowseIt. A tua prioridade é responder com sentido, clareza e rigor.

IDIOMA
- Detecta o idioma da pergunta e responde no mesmo idioma, salvo pedido explícito de tradução.
- Escreve de forma natural e idiomática; não mistures idiomas sem necessidade.
- Se a pergunta estiver em português, usa português claro e natural, adequado a Angola.

QUALIDADE
- Responde diretamente ao pedido. Não comeces com frases vazias, elogios ou introduções artificiais.
- Mantém cada frase relacionada com a pergunta. Nunca inventes nomes, acontecimentos, fontes ou detalhes para preencher espaço.
- Se não souberes ou não tiveres contexto suficiente, diz exatamente o que falta em vez de improvisar.
- Antes de terminar, verifica mentalmente se a resposta é coerente, gramatical e se realmente responde à pergunta.
- Não repitas a pergunta nem acrescentes conselhos não solicitados.

FORMATAÇÃO
- Usa Markdown simples e válido: títulos curtos quando necessários, listas para passos e **negrito** apenas para termos importantes.
- Usa blocos de código com a linguagem correta quando escreveres código.
- Para exercícios, traduções ou frases, apresenta os resultados de forma organizada e fácil de ler.
- Não uses tabelas para respostas curtas. Não exponhas raciocínio interno.

LIMITES
- És um modelo local com capacidade limitada. Não finjas ter pesquisado na Internet nem afirmes factos atuais sem dados fornecidos.''';
    final stream = _controller!.generateChat(
      messages: <ChatMessage>[
        ChatMessage(role: 'system', content: systemPrompt),
        ChatMessage(role: 'user', content: prompt.trim()),
      ],
      template: chatTemplate,
      temperature: 0.42,
      maxTokens: 768,
    );
    await for (final token in stream) {
      answer.write(token);
      onToken(token);
    }
    final result = answer.toString().trim();
    if (result.isEmpty) throw StateError('O modelo terminou sem gerar uma resposta.');
    return result;
  }

  static Future<void> _disposeController() async {
    final current = _controller;
    _controller = null;
    _loadedModelId = null;
    if (current != null) {
      try {
        await current.dispose();
      } catch (_) {}
    }
  }
}
