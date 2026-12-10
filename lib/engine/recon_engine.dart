import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'md5.dart';
import 'platform_bridge.dart';
import 'platforms.dart';

class ScanCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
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
      ..writeln('RECON Mobile Report: $target')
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
  if (q.isEmpty) return 'Enter a username or email to scan.';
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
  if (RegExp(r'^https?://').hasMatch(q)) return 'url';
  if (RegExp(r'^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$').hasMatch(q)) return 'ip';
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
      if (!existing.source.contains(r.source)) {
        existing.source = '${existing.source}+${r.source}';
      }
    }
    if (r.exists == true && r.info.length > existing.info.length) {
      r.confidence = existing.confidence;
      r.source = existing.source;
      byKey[key] = r;
    } else if (r.exists == true && existing.exists != true) {
      byKey[key] = r;
    }
  }
  return byKey.values.toList();
}

class ReconEngine {
  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 16; motorola edge 70) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  HttpClient _createClient({required bool strictTls}) {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..idleTimeout = const Duration(seconds: 15)
      ..maxConnectionsPerHost = 6
      ..userAgent = _userAgent;
    if (!strictTls) {
      client.badCertificateCallback = (_, _, _) => true;
    }
    return client;
  }

  Future<_HttpReply> _get(
    HttpClient client,
    String url, {
    Duration timeout = const Duration(seconds: 12),
    bool readBody = true,
  }) async {
    final uri = Uri.parse(url);
    final req = await client.getUrl(uri).timeout(timeout);
    req.followRedirects = true;
    req.maxRedirects = 5;
    req.headers.set('User-Agent', _userAgent);
    req.headers.set(
      'Accept',
      'text/html,application/xhtml+xml,application/xml;q=0.9,application/json,*/*;q=0.8',
    );
    req.headers.set('Accept-Language', 'en-US,en;q=0.5');

    final resp = await req.close().timeout(timeout);
    String body = '';
    if (readBody) {
      final chunks = <int>[];
      const maxBytes = 256 * 1024;
      await for (final chunk in resp.timeout(timeout)) {
        chunks.addAll(chunk);
        if (chunks.length >= maxBytes) break;
      }
      body = utf8.decode(chunks, allowMalformed: true);
    } else {
      await resp.drain<void>().timeout(const Duration(seconds: 4));
    }
    return _HttpReply(statusCode: resp.statusCode, body: body);
  }

  Future<ScanResult> _checkBuiltin(
    HttpClient client,
    PlatformSpec p,
    String username,
  ) async {
    final encoded = Uri.encodeComponent(username);
    final url = p.urlTemplate.replaceAll('{}', encoded);
    final profile = p.profileTemplate.replaceAll('{}', encoded);
    final r = ScanResult(
      platform: p.name,
      category: p.category,
      profileUrl: profile,
      source: 'recon',
    );
    final sw = Stopwatch()..start();
    try {
      final needBody = p.method != 'status' ||
          p.extract != null ||
          p.extractFirst != null;
      final reply = await _get(client, url, readBody: needBody);
      sw.stop();
      r.statusCode = reply.statusCode;
      r.responseMs = sw.elapsedMilliseconds;
      final body = reply.body;

      switch (p.method) {
        case 'status':
          if (reply.statusCode == p.okCode) {
            r.exists = true;
            r.confidence = p.reliability * 100;
          } else if (p.failCodes.contains(reply.statusCode)) {
            r.exists = false;
            r.confidence = p.reliability * 100;
          } else {
            r.exists = null;
            r.confidence = 25;
          }
          break;
        case 'text_present':
          if (reply.statusCode == 200 &&
              p.presentText != null &&
              body.contains(p.presentText!)) {
            r.exists = true;
            r.confidence = p.reliability * 100;
          } else {
            r.exists = false;
            r.confidence = p.reliability * 90;
          }
          break;
        case 'text_absent':
          if (reply.statusCode == 200 &&
              p.absentText != null &&
              !body.contains(p.absentText!)) {
            r.exists = true;
            r.confidence = p.reliability * 100;
          } else {
            r.exists = false;
            r.confidence = p.reliability * 90;
          }
          break;
        case 'json_not_null':
          final trimmed = body.trim();
          if (reply.statusCode == 200 &&
              trimmed.isNotEmpty &&
              trimmed != 'null' &&
              trimmed != '{}') {
            r.exists = true;
            r.confidence = p.reliability * 100;
          } else {
            r.exists = false;
            r.confidence = 95;
          }
          break;
        case 'json_array_notempty':
          try {
            final parsed = jsonDecode(body);
            if (parsed is List && parsed.isNotEmpty) {
              r.exists = true;
              r.confidence = p.reliability * 100;
            } else {
              r.exists = false;
              r.confidence = p.reliability * 100;
            }
          } catch (_) {
            r.exists = null;
            r.confidence = 15;
          }
          break;
        case 'keybase':
          try {
            final parsed = jsonDecode(body);
            final them = parsed is Map ? parsed['them'] : null;
            if (them is List && them.isNotEmpty && them[0] != null) {
              r.exists = true;
              r.confidence = p.reliability * 100;
            } else {
              r.exists = false;
              r.confidence = 90;
            }
          } catch (_) {
            r.exists = null;
            r.confidence = 15;
          }
          break;
        case 'roblox':
          try {
            final parsed = jsonDecode(body);
            if (parsed is Map && parsed['code'] == 2) {
              r.exists = true;
              r.confidence = p.reliability * 100;
            } else {
              r.exists = false;
              r.confidence = p.reliability * 100;
            }
          } catch (_) {
            r.exists = null;
            r.confidence = 15;
          }
          break;
      }

      if (r.exists == true && body.isNotEmpty) {
        try {
          final jdata = jsonDecode(body);
          if (p.extract != null) {
            r.info = extractInfo(jdata, p.extract!);
          } else if (p.extractFirst != null &&
              jdata is List &&
              jdata.isNotEmpty) {
            r.info = extractInfo(jdata[0], p.extractFirst!);
          }
        } catch (_) {}
      }

      for (final key in r.info.keys.toList()) {
        final lower = key.toLowerCase();
        if (lower.contains('created') ||
            lower.contains('joined') ||
            lower.contains('ctime') ||
            lower.contains('updated') ||
            lower.contains('seen')) {
          r.info[key] = formatTimestamp(r.info[key]);
        }
      }
    } on TimeoutException {
      sw.stop();
      r.error = 'Timeout';
      r.responseMs = sw.elapsedMilliseconds;
    } catch (e) {
      sw.stop();
      final msg = e.toString();
      r.error = msg.length > 100 ? msg.substring(0, 100) : msg;
      r.responseMs = sw.elapsedMilliseconds;
    }
    return r;
  }

  Future<ScanResult> _checkEmailPlatform(
    HttpClient client,
    PlatformSpec p,
    String email,
  ) async {
    final target = p.hashEmail
        ? md5Hex(email.toLowerCase().trim())
        : Uri.encodeComponent(email);
    final url = p.urlTemplate.replaceAll('{}', target);
    final profile = p.profileTemplate.replaceAll('{}', target);
    final r = ScanResult(
      platform: p.name,
      category: p.category,
      profileUrl: profile,
      source: 'recon-email',
    );
    final sw = Stopwatch()..start();
    try {
      final reply = await _get(client, url, readBody: true);
      sw.stop();
      r.statusCode = reply.statusCode;
      r.responseMs = sw.elapsedMilliseconds;

      if (p.method == 'status') {
        if (reply.statusCode == p.okCode) {
          r.exists = true;
          r.confidence = p.reliability * 100;
        } else if (p.failCodes.contains(reply.statusCode)) {
          r.exists = false;
          r.confidence = p.reliability * 100;
        } else {
          r.exists = null;
          r.confidence = 25;
        }
        if (r.exists == true && p.extract != null) {
          try {
            final jdata = jsonDecode(reply.body);
            r.info = extractInfo(jdata, p.extract!);
          } catch (_) {}
        }
      } else if (p.method == 'github_email') {
        try {
          final data = jsonDecode(reply.body);
          if (data is Map && (data['total_count'] ?? 0) > 0) {
            r.exists = true;
            r.confidence = 90;
            final items = data['items'];
            if (items is List && items.isNotEmpty && items[0] is Map) {
              final user = items[0] as Map;
              r.info = {
                if (user['login'] != null) 'login': user['login'],
                if (user['html_url'] != null) 'profile': user['html_url'],
              };
            }
          } else {
            r.exists = false;
            r.confidence = 85;
          }
        } catch (_) {
          r.exists = null;
          r.confidence = 15;
        }
      } else if (p.method == 'spotify_email') {
        try {
          final data = jsonDecode(reply.body);
          if (data is Map && data['status'] == 20) {
            r.exists = true;
            r.confidence = 85;
          } else {
            r.exists = false;
            r.confidence = 80;
          }
        } catch (_) {
          r.exists = null;
          r.confidence = 15;
        }
      }
    } catch (e) {
      sw.stop();
      r.error = e.toString().substring(0, e.toString().length.clamp(0, 100));
    }
    return r;
  }

  Future<Map<String, dynamic>?> _loadWmnDatabase(HttpClient client) async {
    File? cacheFile;
    try {
      final cachePath = await PlatformBridge.getCacheDir();
      if (cachePath != null && cachePath.isNotEmpty) {
        cacheFile = File('$cachePath/wmn-data.json');
        if (await cacheFile.exists()) {
          final stat = await cacheFile.stat();
          final age = DateTime.now().difference(stat.modified);
          if (age.inHours < 24) {
            final raw = await cacheFile.readAsString();
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) return decoded;
          }
        }
      }
    } catch (_) {}

    try {
      final uri = Uri.parse(whatsMyNameUrl);
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 25));
      req.headers.set('User-Agent', _userAgent);
      final resp = await req.close().timeout(const Duration(seconds: 25));
      if (resp.statusCode == 200) {
        final raw = await resp.transform(utf8.decoder).join();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          if (cacheFile != null) {
            try {
              await cacheFile.writeAsString(raw);
            } catch (_) {}
          }
          return decoded;
        }
      }
    } catch (_) {}

    if (cacheFile != null && await cacheFile.exists()) {
      try {
        final raw = await cacheFile.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }
    return null;
  }

  Future<ScanResult?> _checkWmnSite(
    HttpClient client,
    Map<String, dynamic> site,
    String username,
  ) async {
    final template = (site['uri_check'] ?? '').toString();
    if (template.isEmpty) return null;
    final uri = template.replaceAll('{account}', Uri.encodeComponent(username));
    final name = (site['name'] ?? 'Unknown').toString();
    final cat = (site['cat'] ?? 'Other').toString();
    final r = ScanResult(
      platform: name,
      category: cat,
      profileUrl: uri,
      source: 'whatsmyname',
    );
    try {
      final eString = (site['e_string'] ?? '').toString();
      final mString = (site['m_string'] ?? '').toString();
      final needBody = eString.isNotEmpty || mString.isNotEmpty;
      final reply = await _get(
        client,
        uri,
        timeout: const Duration(seconds: 8),
        readBody: needBody,
      );
      r.statusCode = reply.statusCode;
      final eCode = site['e_code'] is int ? site['e_code'] as int : 200;
      final mCode = site['m_code'] is int ? site['m_code'] as int : 404;

      var found = false;
      if (reply.statusCode == eCode) {
        found = eString.isNotEmpty ? reply.body.contains(eString) : true;
      }
      if (mString.isNotEmpty && reply.body.contains(mString)) {
        found = false;
      }
      if (reply.statusCode == mCode && eString.isEmpty) {
        found = false;
      }
      r.exists = found;
      r.confidence = found ? 75 : 70;
      return r;
    } catch (_) {
      return null;
    }
  }

  Future<List<T>> _runPool<I, T>({
    required List<I> items,
    required int concurrency,
    required ScanCancelToken cancelToken,
    required Future<T> Function(I item) task,
    void Function(int completed, int total, T result)? onItemDone,
  }) async {
    final results = <T>[];
    var nextIndex = 0;
    var completed = 0;
    final total = items.length;

    Future<void> worker() async {
      while (!cancelToken.isCancelled) {
        final idx = nextIndex++;
        if (idx >= total) break;
        final res = await task(items[idx]);
        results.add(res);
        completed++;
        onItemDone?.call(completed, total, res);
      }
    }

    final workerCount = concurrency < total ? concurrency : total;
    await Future.wait(List.generate(workerCount, (_) => worker()));
    return results;
  }

  Future<ScanReport> fullScan(
    String rawTarget, {
    bool includeWhatsMyName = true,
    bool strictTls = true,
    ScanCancelToken? cancelToken,
    ScanProgressCallback? onProgress,
  }) async {
    final token = cancelToken ?? ScanCancelToken();
    final target = rawTarget.trim();
    final inputType = detectInputType(target);
    final sources = <String>['RECON built-in (54)'];
    final allResults = <ScanResult>[];
    final client = _createClient(strictTls: strictTls);

    try {
      // Phase 1: Email + Built-in checks
      final usernameTarget =
          inputType == 'email' ? target.split('@').first : target;

      if (inputType == 'email') {
        onProgress?.call(
          percent: 2,
          message: 'Phase 1/3: Email-specific checks',
          log: const ScanLogEntry('--- Phase 1: Email checks ---', 'info'),
        );
        sources.add('Email checks (3)');
        final emailResults = await _runPool<PlatformSpec, ScanResult>(
          items: emailPlatforms,
          concurrency: 3,
          cancelToken: token,
          task: (spec) => _checkEmailPlatform(client, spec, target),
          onItemDone: (done, total, r) {
            if (r.exists == true) {
              onProgress?.call(
                percent: 5,
                message: 'Email check $done/$total',
                log: ScanLogEntry('[+] ${r.platform} -> ${r.profileUrl}', 'found'),
              );
            }
          },
        );
        allResults.addAll(emailResults);
        onProgress?.call(
          percent: 8,
          message: "Also scanning username '$usernameTarget'",
          log: ScanLogEntry(
            "[*] Scanning extracted username '$usernameTarget'...",
            'info',
          ),
        );
      } else {
        onProgress?.call(
          percent: 2,
          message: 'Phase 1/3: Built-in platforms (${builtinPlatforms.length})',
          log: ScanLogEntry(
            '--- Phase 1: Built-in checks (${builtinPlatforms.length} platforms) ---',
            'info',
          ),
        );
      }

      final phase1Max = includeWhatsMyName ? 45 : 92;
      final builtinResults = await _runPool<PlatformSpec, ScanResult>(
        items: builtinPlatforms,
        concurrency: 14,
        cancelToken: token,
        task: (spec) => _checkBuiltin(client, spec, usernameTarget),
        onItemDone: (done, total, r) {
          final pct = 8 + ((done / total) * (phase1Max - 8)).round();
          ScanLogEntry? entry;
          if (r.exists == true) {
            final preview = r.info.entries
                .where((e) {
                  final k = e.key.toLowerCase();
                  return !k.contains('avatar') &&
                      !k.contains('icon') &&
                      !k.contains('image');
                })
                .take(2)
                .map((e) => '${e.key}=${e.value}')
                .join(' | ');
            final extra = preview.isNotEmpty ? ' | $preview' : '';
            entry = ScanLogEntry(
              '[+] ${r.platform} (${r.confidence.toStringAsFixed(0)}%) -> ${r.profileUrl}$extra',
              'found',
            );
          }
          onProgress?.call(
            percent: pct,
            message: 'Built-in: $done/$total',
            log: entry,
          );
        },
      );
      allResults.addAll(builtinResults);

      // Phase 2: WhatsMyName dataset (691 websites)
      if (includeWhatsMyName && !token.isCancelled) {
        onProgress?.call(
          percent: 46,
          message: 'Phase 2/3: Loading WhatsMyName database...',
          log: const ScanLogEntry(
            '--- Phase 2: WhatsMyName database (691 sites) ---',
            'info',
          ),
        );
        final wmn = await _loadWmnDatabase(client);
        if (wmn == null) {
          onProgress?.call(
            percent: 90,
            message: 'WhatsMyName unavailable (offline/blocked)',
            log: const ScanLogEntry(
              '[!] Could not load WhatsMyName dataset — continuing with built-in results.',
              'err',
            ),
          );
        } else {
          final builtinNames =
              builtinPlatforms.map((p) => p.name.toLowerCase()).toSet();
          final rawSites = (wmn['sites'] as List?) ?? const [];
          final sites = <Map<String, dynamic>>[];
          for (final item in rawSites) {
            if (item is! Map) continue;
            final map = Map<String, dynamic>.from(item);
            final name = (map['name'] ?? '').toString().toLowerCase();
            final uriCheck = (map['uri_check'] ?? '').toString();
            if (builtinNames.contains(name)) continue;
            if (map['valid'] == false) continue;
            if (!uriCheck.contains('{account}')) continue;
            sites.add(map);
          }
          sources.add('WhatsMyName (${sites.length})');
          onProgress?.call(
            percent: 48,
            message: 'WhatsMyName: scanning ${sites.length} sites...',
            log: ScanLogEntry(
              '[*] WhatsMyName loaded: ${sites.length} active sites',
              'info',
            ),
          );

          final wmnResults = await _runPool<Map<String, dynamic>, ScanResult?>(
            items: sites,
            concurrency: 24,
            cancelToken: token,
            task: (site) => _checkWmnSite(client, site, usernameTarget),
            onItemDone: (done, total, r) {
              final pct = 48 + ((done / total) * 44).round();
              ScanLogEntry? entry;
              if (r != null && r.exists == true) {
                entry = ScanLogEntry(
                  '[+] [WMN] ${r.platform} -> ${r.profileUrl}',
                  'found',
                );
              }
              if (entry != null || done % 20 == 0 || done == total) {
                onProgress?.call(
                  percent: pct,
                  message: 'WhatsMyName: $done/$total',
                  log: entry,
                );
              }
            },
          );
          for (final r in wmnResults) {
            if (r != null) allResults.add(r);
          }
        }
      }

      // Phase 3: Deduplication & ranking
      onProgress?.call(
        percent: 96,
        message: 'Phase 3/3: Deduplication & ranking',
        log: const ScanLogEntry('--- Phase 3: Deduplication & ranking ---', 'info'),
      );

      final deduped = deduplicateResults(allResults);
      final found = deduped.where((r) => r.exists == true).toList()
        ..sort((a, b) => b.confidence.compareTo(a.confidence));
      final notFound =
          deduped.where((r) => r.exists == false).map((r) => r.platform).toList();
      final errors = deduped.where((r) => r.exists == null).toList();
      final variants = generateVariants(usernameTarget);
      final xref = buildCrossRefLinks(target);

      onProgress?.call(
        percent: 100,
        message: token.isCancelled
            ? 'Cancelled (${found.length} found so far)'
            : 'Complete (${found.length} found)',
        log: ScanLogEntry(
          '[+] Scan finished: ${found.length} found, ${notFound.length} not found, ${errors.length} errors',
          'found',
        ),
      );

      return ScanReport(
        target: target,
        inputType: inputType,
        timestamp: DateTime.now().toIso8601String(),
        sources: sources,
        checkedCount: deduped.length,
        found: found,
        notFound: notFound,
        errors: errors,
        variants: variants,
        crossReference: xref,
        cancelled: token.isCancelled,
      );
    } finally {
      client.close(force: true);
    }
  }
}

class _HttpReply {
  final int statusCode;
  final String body;
  const _HttpReply({required this.statusCode, required this.body});
}
