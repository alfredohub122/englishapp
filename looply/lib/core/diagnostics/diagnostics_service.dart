import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda relatórios locais sem incluir prompts, URLs completos ou dados de conta.
class DiagnosticReport {
  const DiagnosticReport({
    required this.id,
    required this.area,
    required this.title,
    required this.message,
    required this.errorType,
    required this.stackTrace,
    required this.timestamp,
    required this.metadata,
    required this.isCrash,
  });

  final String id;
  final String area;
  final String title;
  final String message;
  final String errorType;
  final String stackTrace;
  final DateTime timestamp;
  final Map<String, dynamic> metadata;
  final bool isCrash;

  factory DiagnosticReport.fromJson(Map<String, dynamic> json) {
    final rawMetadata = json['metadata'];
    final safeMetadata = <String, dynamic>{};
    if (rawMetadata is Map) {
      for (final entry in rawMetadata.entries) {
        try {
          safeMetadata[entry.key.toString()] = entry.value;
        } catch (_) {
          // Um campo danificado não invalida o relatório completo.
        }
      }
    }

    return DiagnosticReport(
      id: _safeString(json['id'], DateTime.now().microsecondsSinceEpoch.toString()),
      area: _safeString(json['area'], 'startup'),
      title: _safeString(json['title'], 'Erro registado'),
      message: _safeString(json['message'], 'Sem descrição disponível.'),
      errorType: _safeString(json['errorType'], 'UnknownError'),
      stackTrace: _safeString(json['stackTrace'], ''),
      timestamp: _parseTimestamp(json['timestamp']),
      metadata: safeMetadata,
      isCrash: json['isCrash'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'area': area,
        'title': title,
        'message': message,
        'errorType': errorType,
        'stackTrace': stackTrace,
        'timestamp': timestamp.toIso8601String(),
        'metadata': metadata,
        'isCrash': isCrash,
      };

  static DateTime _parseTimestamp(Object? value) {
    try {
      if (value is num) {
        final milliseconds = value.toInt();
        if (milliseconds >= -62135596800000 && milliseconds <= 253402300799999) {
          return DateTime.fromMillisecondsSinceEpoch(milliseconds);
        }
      }
      final parsed = DateTime.tryParse(value?.toString() ?? '');
      return parsed ?? DateTime.now();
    } catch (_) {
      return DateTime.now();
    }
  }
}

String _safeString(Object? value, String fallback) {
  try {
    final result = value?.toString().trim() ?? '';
    if (result.isEmpty) return fallback;
    return result.length > 30000 ? result.substring(0, 30000) : result;
  } catch (_) {
    return fallback;
  }
}

class DiagnosticsService {
  DiagnosticsService._();

  static const String _reportsKey = 'browseit_diagnostics_reports_v1';
  static const String _pendingCrashKey = 'browseit_pending_crash_report';
  static const String _pendingIssueKey = 'browseit_pending_native_issue_report';
  static const String _activeAreaKey = 'browseit_active_area';
  static const int _maximumReports = 40;

  static void installFlutterHandlers() {
    FlutterError.onError = (FlutterErrorDetails details) {
      try {
        FlutterError.presentError(details);
      } catch (_) {}
      unawaited(record(
        area: 'startup',
        title: 'Erro não tratado no Flutter',
        error: details.exception,
        stackTrace: details.stack,
        isCrash: false,
        metadata: <String, Object?>{
          'library': details.library ?? 'Flutter',
          'context': details.context?.toDescription() ?? '',
          'platform': defaultTargetPlatform.name,
        },
      ));
    };

    ui.PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      unawaited(record(
        area: 'startup',
        title: 'Exceção Dart não tratada',
        error: error,
        stackTrace: stack,
        isCrash: false,
        metadata: <String, Object?>{
          'platform': defaultTargetPlatform.name,
          'source': 'PlatformDispatcher',
        },
      ));
      return true;
    };
  }

  static Future<void> setActiveArea(String area) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_activeAreaKey, area);
    } catch (_) {}
  }

  static Future<void> clearActiveArea(String expectedArea) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (preferences.getString(_activeAreaKey) == expectedArea) {
        await preferences.remove(_activeAreaKey);
      }
    } catch (_) {}
  }

  static Future<void> setActivePhase(String phase) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('browseit_active_ai_phase', phase);
    } catch (_) {}
  }

  static Future<void> clearActivePhase() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove('browseit_active_ai_phase');
    } catch (_) {}
  }

  static Future<void> record({
    required String area,
    required String title,
    String? message,
    Object? error,
    StackTrace? stackTrace,
    String? rawStackTrace,
    String? errorType,
    Map<String, Object?> metadata = const <String, Object?>{},
    bool isCrash = false,
  }) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final activeArea = preferences.getString(_activeAreaKey);
      final resolvedArea = area == 'startup' && activeArea != null ? activeArea : area;
      final safeMetadata = <String, dynamic>{};
      for (final entry in metadata.entries) {
        final value = entry.value;
        if (value == null || value is String || value is num || value is bool) {
          safeMetadata[entry.key] = value;
        } else {
          safeMetadata[entry.key] = _safeString(value, '<indisponível>');
        }
      }

      final errorMessage = error == null ? (message ?? '') : _safeString(error, 'Erro sem descrição.');
      final report = DiagnosticReport(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        area: resolvedArea,
        title: _safeString(title, 'Erro registado'),
        message: errorMessage.trim().isEmpty ? 'Sem mensagem de erro fornecida.' : errorMessage.trim(),
        errorType: errorType ?? error?.runtimeType.toString() ?? 'DiagnosticEvent',
        stackTrace: _safeString(stackTrace ?? rawStackTrace, ''),
        timestamp: DateTime.now(),
        metadata: safeMetadata,
        isCrash: isCrash,
      );

      await _appendReport(preferences, report);
      await preferences.setString('browseit_last_report_$resolvedArea', jsonEncode(report.toJson()));
      if (isCrash) {
        await preferences.setString(_pendingCrashKey, jsonEncode(report.toJson()));
      }
    } catch (storageError, storageStack) {
      debugPrint('BrowseIt diagnostics storage failed: $storageError\n$storageStack');
    }
  }

  static Future<void> _appendReport(SharedPreferences preferences, DiagnosticReport report) async {
    final existing = preferences.getStringList(_reportsKey) ?? <String>[];
    existing.removeWhere((raw) {
      try {
        final decoded = jsonDecode(raw);
        return decoded is Map && decoded['id']?.toString() == report.id;
      } catch (_) {
        return true;
      }
    });
    existing.insert(0, jsonEncode(report.toJson()));
    await preferences.setStringList(_reportsKey, existing.take(_maximumReports).toList(growable: false));
  }

  /// Decode first and only consume the pending entry after a safe report exists.
  /// Corrupt JSON is converted into a readable recovery report instead of
  /// making the next launch lose the crash cause or fail to render the screen.
  static Future<DiagnosticReport?> consumePendingStartupCrash() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_pendingCrashKey);
      if (raw == null || raw.isEmpty) return null;

      DiagnosticReport report;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) throw const FormatException('O relatório não contém um objeto JSON.');
        report = DiagnosticReport.fromJson(Map<String, dynamic>.from(decoded));
      } catch (error) {
        report = DiagnosticReport(
          id: 'corrupt-${DateTime.now().microsecondsSinceEpoch}',
          area: 'startup',
          title: 'Relatório de crash recuperado parcialmente',
          message: 'O BrowseIt terminou inesperadamente, mas os dados do relatório estavam danificados: ${_safeString(error, 'erro de leitura')}',
          errorType: 'CORRUPTED_CRASH_REPORT',
          stackTrace: raw.length > 12000 ? raw.substring(0, 12000) : raw,
          timestamp: DateTime.now(),
          metadata: const <String, dynamic>{'recovery': 'JSON inválido; conteúdo original preservado no stack trace.'},
          isCrash: true,
        );
      }

      await _appendReport(preferences, report);
      await preferences.remove(_pendingCrashKey);
      return report;
    } catch (error, stack) {
      debugPrint('BrowseIt pending crash recovery failed: $error\n$stack');
      return null;
    }
  }

  static Future<List<DiagnosticReport>> loadReports({String? area}) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await _importPendingNativeIssue(preferences);
      final rawReports = preferences.getStringList(_reportsKey) ?? <String>[];
      final reports = <DiagnosticReport>[];
      for (final raw in rawReports) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            final report = DiagnosticReport.fromJson(Map<String, dynamic>.from(decoded));
            if (area == null || report.area == area) reports.add(report);
          }
        } catch (_) {
          // Ignora apenas o registo individual danificado.
        }
      }
      reports.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return reports;
    } catch (_) {
      return const <DiagnosticReport>[];
    }
  }

  static Future<void> _importPendingNativeIssue(SharedPreferences preferences) async {
    try {
      final raw = preferences.getString(_pendingIssueKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final report = DiagnosticReport.fromJson(Map<String, dynamic>.from(decoded));
        await _appendReport(preferences, report);
        await preferences.remove(_pendingIssueKey);
      }
    } catch (_) {
      // Mantém o relatório pendente para nova tentativa se o armazenamento falhar.
    }
  }

  static Future<void> clearReports({String? area}) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (area == null) {
        await preferences.remove(_reportsKey);
        return;
      }
      final remaining = (preferences.getStringList(_reportsKey) ?? <String>[]).where((raw) {
        try {
          final decoded = jsonDecode(raw);
          return decoded is Map && decoded['area']?.toString() != area;
        } catch (_) {
          return false;
        }
      }).toList(growable: false);
      await preferences.setStringList(_reportsKey, remaining);
      await preferences.remove('browseit_last_report_$area');
    } catch (_) {}
  }
}
