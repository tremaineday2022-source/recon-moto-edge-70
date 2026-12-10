import 'dart:convert';

import 'platforms.dart';

class ScanCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class ApiKeysConfig {
  final String hibpApiKey;
  final String hunterApiKey;

  const ApiKeysConfig({
    this.hibpApiKey = '',
    this.hunterApiKey = '',
  });
}

class ScanConfig {
  final bool enableBuiltin;
  final bool enableWhatsMyName;
  final bool enableSherlock;
  final bool enableMaigret;
  final int maigretLimit; // 250, 500, 1500, or 0 for all active
  final bool enableBlackbirdHolehe;
  final bool enableSpiderFootPassive;
  final bool strictTls;
  final ApiKeysConfig apiKeys;

  const ScanConfig({
    this.enableBuiltin = true,
    this.enableWhatsMyName = true,
    this.enableSherlock = true,
    this.enableMaigret = true,
    this.maigretLimit = 500,
    this.enableBlackbirdHolehe = true,
    this.enableSpiderFootPassive = true,
    this.strictTls = true,
    this.apiKeys = const ApiKeysConfig(),
  });
}

class ScanResult {
  final String platform;
  final String category;
  final String profileUrl;
  bool? exists;
  double confidence;
  String source;
  int? statusCode;
  int responseMs;
  String? error;
  Map<String, dynamic> info;

  ScanResult({
    required this.platform,
    required this.category,
    required this.profileUrl,
    this.exists,
    this.confidence = 0.0,
    this.source = 'recon',
    this.statusCode,
    this.responseMs = 0,
    this.error,
    Map<String, dynamic>? info,
  }) : info = info ?? {};

  Map<String, dynamic> toJson() => {
        'platform': platform,
        'category': category,
        'profile_url': profileUrl,
        'exists': exists,
        'confidence': confidence,
        'source': source,
        'status_code': statusCode,
        'response_ms': responseMs,
        'error': error,
        'info': info,
      };
}

class ScanReport {
  final String target;
  final String inputType;
  final String timestamp;
  final List<String> sources;
  final int checkedCount;
  final List<ScanResult> found;
  final List<String> notFound;
  final List<ScanResult> errors;
  final List<String> variants;
  final List<CrossRefTool> crossReference;
  final bool cancelled;

  const ScanReport({
    required this.target,
    required this.inputType,
    required this.timestamp,
    required this.sources,
    required this.checkedCount,
    required this.found,
    required this.notFound,
    required this.errors,
    required this.variants,
    required this.crossReference,
    required this.cancelled,
  });

  Map<String, dynamic> toJson() => {
        'target': target,
        'input_type': inputType,
        'timestamp': timestamp,
        'cancelled': cancelled,
        'sources': sources,
        'summary': {
          'checked': checkedCount,
          'found': found.length,
          'not_found': notFound.length,
          'errors': errors.length,
        },
        'found': found.map((r) => r.toJson()).toList(),
        'not_found': notFound,
        'errors': errors
            .map((e) => {'platform': e.platform, 'error': e.error ?? 'Unknown'})
            .toList(),
        'variants': variants,
        'cross_reference': crossReference.map((c) => c.toJson()).toList(),
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  String toCsv() {
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    final buf = StringBuffer('Platform,Category,URL,Confidence,Source\n');
    for (final r in found) {
      buf.writeln(
        '${q(r.platform)},${q(r.category)},${q(r.profileUrl)},${r.confidence.toStringAsFixed(0)},${q(r.source)}',
      );
    }
    return buf.toString();
  }

  String toTxt() {
    final buf = StringBuffer()
      ..writeln('RECON Mobile v2.0 Report: $target')
      ..writeln('Type: $inputType')
      ..writeln('Date: $timestamp')
      ..writeln('Sources: ${sources.join(', ')}')
      ..writeln('')
      ..writeln('=== FOUND (${found.length}) ===');
    for (final r in found) {
      buf.writeln(
        '[${r.confidence.toStringAsFixed(0)}%] ${r.platform} (${r.source}) -> ${r.profileUrl}',
      );
      for (final entry in r.info.entries) {
        final lower = entry.key.toLowerCase();
        if (lower.contains('avatar') ||
            lower.contains('icon') ||
            lower.contains('image') ||
            lower.contains('banner')) {
          continue;
        }
        buf.writeln('    ${entry.key}: ${entry.value}');
      }
    }
    buf
      ..writeln('')
      ..writeln('=== VARIANTS (${variants.length}) ===');
    for (final v in variants) {
      buf.writeln('  @$v');
    }
    return buf.toString();
  }
}

class ScanLogEntry {
  final String text;
  final String type; // 'info', 'found', 'err'
  const ScanLogEntry(this.text, this.type);
}

typedef ScanProgressCallback = void Function({
  required int percent,
  required String message,
  ScanLogEntry? log,
});

/// Input validation hardened per GitHub Issue #1 recommendations.
String? validateTarget(String raw) {
  final q = raw.trim();
  if (q.isEmpty) return 'Enter a username, email, domain, IP, URL, or phone.';
  if (q.length > 200) return 'Target is too long (max 200 characters).';
  if (q.startsWith('-')) return 'Target cannot start with a hyphen (-).';
  if (q.contains('..') || q.contains('\\')) {
    return 'Target contains disallowed path characters.';
  }
  if (RegExp(r'[\x00-\x1f\x7f*?;|<>$`"\x27]').hasMatch(q)) {
    return 'Target contains invalid control or shell characters.';
  }
  final type = detectInputType(q);
  if (type == 'username') {
    if (q.contains('/') || q.contains(' ')) {
      return 'Usernames cannot contain spaces or slashes.';
    }
    if (!RegExp(r'^[A-Za-z0-9._@+\-]+$').hasMatch(q)) {
      return 'Username contains unsupported characters.';
    }
  }
  return null;
}

String detectInputType(String query) {
  final q = query.trim();
  if (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(q)) return 'email';
  if (RegExp(r'^\+?\d[\d\s\-()]{7,}$').hasMatch(q)) return 'phone';
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(q)) return 'url';
  if (RegExp(r'^(\d{1,3}\.){3}\d{1,3}$').hasMatch(q)) return 'ip';
  if (RegExp(r'^[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+\.[a-zA-Z]{2,}$').hasMatch(q) ||
      RegExp(r'^[a-zA-Z0-9-]+\.(com|org|net|io|dev|app|co|ai|gov|edu|uk|de|fr|jp|ca|au|in|me|info|xyz|gg|tv|sh)$',
              caseSensitive: false)
          .hasMatch(q)) {
    return 'domain';
  }
  return 'username';
}

List<String> generateVariants(String username) {
  final base = username.toLowerCase().trim();
  if (base.isEmpty) return const [];
  final variants = <String>{};
  final parts = base.split(RegExp(r'[._\-]')).where((p) => p.isNotEmpty).toList();
  if (parts.length > 1) {
    for (final sep in const ['', '_', '.', '-']) {
      final v = parts.join(sep);
      if (v != base) variants.add(v);
    }
  }
  final numMatch = RegExp(r'^(.+?)(\d{1,4})$').firstMatch(base);
  if (numMatch != null && numMatch.group(1)!.length >= 2) {
    variants.add(numMatch.group(1)!);
  }
  for (final pfx in const ['real', 'the', 'official', 'its', 'iam', 'im', 'not']) {
    if (base.startsWith(pfx) && base.length > pfx.length + 1) {
      variants.add(base.substring(pfx.length));
    } else if (!base.startsWith(pfx)) {
      variants.add('$pfx$base');
    }
  }
  if (base.startsWith('_') && base.length > 1) {
    variants.add(base.substring(1));
  } else if (!base.startsWith('_')) {
    variants.add('_$base');
  }
  for (final sfx in const ['xo', 'xx', 'x', 'irl']) {
    if (base.endsWith(sfx) && base.length > sfx.length + 2) {
      variants.add(base.substring(0, base.length - sfx.length));
    }
  }
  variants.remove(base);
  final sorted = variants.toList()..sort();
  return sorted.take(12).toList();
}

dynamic extractNested(dynamic data, String path) {
  dynamic current = data;
  for (final segment in path.split('.')) {
    if (current is Map && current.containsKey(segment)) {
      current = current[segment];
    } else if (current is List) {
      final idx = int.tryParse(segment);
      if (idx != null && idx >= 0 && idx < current.length) {
        current = current[idx];
      } else {
        return null;
      }
    } else {
      return null;
    }
  }
  return current;
}

dynamic extractByPathList(dynamic data, List<dynamic> pathParts) {
  dynamic current = data;
  for (final part in pathParts) {
    if (current is Map && current.containsKey(part.toString())) {
      current = current[part.toString()];
    } else if (current is List) {
      final idx = part is int ? part : int.tryParse(part.toString());
      if (idx != null && idx >= 0 && idx < current.length) {
        current = current[idx];
      } else {
        return null;
      }
    } else {
      return null;
    }
  }
  return current;
}

Map<String, dynamic> extractInfo(dynamic data, Map<String, String> mapping) {
  final info = <String, dynamic>{};
  for (final entry in mapping.entries) {
    var val = extractNested(data, entry.value);
    if (val != null && val != '' && !(val is List && val.isEmpty)) {
      if (val is String && val.length > 250) {
        val = '${val.substring(0, 250)}...';
      }
      info[entry.key] = val;
    }
  }
  return info;
}

String? formatTimestamp(dynamic ts) {
  if (ts == null) return null;
  try {
    if (ts is num) {
      final millis = ts > 1e12 ? ts.toInt() : (ts * 1000).toInt();
      final dt = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal();
      return '${dt.year.toString().padLeft(4, '0')}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';
    }
    if (ts is String && ts.contains('T') && ts.length >= 10) {
      return ts.substring(0, 10);
    }
    return ts.toString();
  } catch (_) {
    return ts.toString();
  }
}

List<ScanResult> deduplicateResults(List<ScanResult> allResults) {
  final byKey = <String, ScanResult>{};
  for (final r in allResults) {
    final key = r.platform.toLowerCase().replaceAll(' ', '').replaceAll('.', '');
    final existing = byKey[key];
    if (existing == null) {
      byKey[key] = r;
      continue;
    }
    if (r.exists == true && existing.exists == true) {
      existing.confidence = (existing.confidence + 10).clamp(0, 99).toDouble();
      final existingParts = existing.source.split('+').toSet();
      for (final s in r.source.split('+')) {
        if (!existingParts.contains(s)) {
          existing.source = '${existing.source}+$s';
          existingParts.add(s);
        }
      }
      if (r.info.isNotEmpty) {
        for (final e in r.info.entries) {
          existing.info.putIfAbsent(e.key, () => e.value);
        }
      }
    } else if (r.exists == true && existing.exists != true) {
      byKey[key] = r;
    }
  }
  return byKey.values.toList();
}
