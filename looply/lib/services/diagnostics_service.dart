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
    return DiagnosticReport(
      id: json['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString(),
      area: json['area']?.toString() ?? 'startup',
      title: json['title']?.toString() ?? 'Erro registado',
      message: json['message']?.toString() ?? 'Sem descrição disponível.',
      errorType: json['errorType']?.toString() ?? 'UnknownError',
      stackTrace: json['stackTrace']?.toString() ?? '',
      timestamp: _parseTimestamp(json['timestamp']),
      metadata: rawMetadata is Map
          ? Map<String, dynamic>.from(rawMetadata)
          : const <String, dynamic>{},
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
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    return DateTime.tryParse(value?.toString() ?? '') ?? DateTime.now();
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
      FlutterError.presentError(details);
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
      // O erro ficou guardado localmente; não deixamos uma exceção Dart
      // assíncrona derrubar o processo quando o runtime permite recuperá-la.
      return true;
    };
  }

  static Future<void> setActiveArea(String area) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_activeAreaKey, area);
    } catch (_) {
      // O registo de contexto nunca deve impedir a operação principal.
    }
  }

  static Future<void> clearActiveArea(String expectedArea) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (preferences.getString(_activeAreaKey) == expectedArea) {
        await preferences.remove(_activeAreaKey);
      }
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
      // Global Flutter handlers report to the component that was active when
      // the exception happened, instead of incorrectly classifying every
      // asynchronous AI/browser exception as a startup failure.
      final activeArea = preferences.getString(_activeAreaKey);
      final resolvedArea = area == 'startup' && activeArea != null
          ? activeArea
          : area;
      final safeMetadata = <String, dynamic>{};
      for (final entry in metadata.entries) {
        final value = entry.value;
        if (value == null || value is String || value is num || value is bool) {
          safeMetadata[entry.key] = value;
        } else {
          safeMetadata[entry.key] = value.toString();
        }
      }

      final report = DiagnosticReport(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        area: resolvedArea,
        title: title,
        message: (error?.toString() ?? message ?? '').trim().isEmpty
            ? 'Sem mensagem de erro fornecida.'
            : (error?.toString() ?? message!).trim(),
        errorType: errorType ?? error?.runtimeType.toString() ?? 'DiagnosticEvent',
        stackTrace: (stackTrace?.toString() ?? rawStackTrace ?? '').trim(),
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

  static Future<void> _appendReport(
    SharedPreferences preferences,
    DiagnosticReport report,
  ) async {
    final existing = preferences.getStringList(_reportsKey) ?? <String>[];
    existing.removeWhere((raw) {
      try {
        return jsonDecode(raw) is Map &&
            (jsonDecode(raw) as Map)['id']?.toString() == report.id;
      } catch (_) {
        return true;
      }
    });
    existing.insert(0, jsonEncode(report.toJson()));
    await preferences.setStringList(
      _reportsKey,
      existing.take(_maximumReports).toList(growable: false),
    );
  }

  static Future<DiagnosticReport?> consumePendingStartupCrash() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_pendingCrashKey);
      if (raw == null || raw.isEmpty) return null;
      await preferences.remove(_pendingCrashKey);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final report = DiagnosticReport.fromJson(Map<String, dynamic>.from(decoded));
      await _appendReport(preferences, report);
      return report;
    } catch (_) {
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
    final raw = preferences.getString(_pendingIssueKey);
    if (raw == null || raw.isEmpty) return;
    await preferences.remove(_pendingIssueKey);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        await _appendReport(
          preferences,
          DiagnosticReport.fromJson(Map<String, dynamic>.from(decoded)),
        );
      }
    } catch (_) {}
  }

  static Future<void> clearReports({String? area}) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (area == null) {
        await preferences.remove(_reportsKey);
        return;
      }
      final remaining = (preferences.getStringList(_reportsKey) ?? <String>[])
          .where((raw) {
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
