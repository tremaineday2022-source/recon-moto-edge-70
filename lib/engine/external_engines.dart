import 'dart:convert';
import 'dart:io';

import 'http_utils.dart';
import 'models.dart';

const String sherlockDbUrl =
    'https://raw.githubusercontent.com/sherlock-project/sherlock/master/sherlock_project/resources/data.json';
const String maigretDbUrl =
    'https://raw.githubusercontent.com/soxoj/maigret/main/maigret/resources/data.json';
const String blackbirdEmailDbUrl =
    'https://raw.githubusercontent.com/antoniaci/blackbird/main/data/email-data.json';
const String blackbirdMetaDbUrl =
    'https://raw.githubusercontent.com/antoniaci/blackbird/main/data/wmn-metadata.json';

/// Native Sherlock engine (481 sites from sherlock-project/sherlock data.json).
Future<List<ScanResult>> runSherlockNative(
  HttpClient client,
  String username, {
  required Set<String> skipNormalizedNames,
  required ScanCancelToken cancelToken,
  required int startPct,
  required int endPct,
  ScanProgressCallback? onProgress,
}) async {
  onProgress?.call(
    percent: startPct,
    message: 'Sherlock: loading site database...',
    log: const ScanLogEntry('--- Sherlock Engine (481 sites) ---', 'info'),
  );

  final rawDb = await loadCachedJsonDataset(
    client,
    cacheFilename: 'sherlock-data.json',
    remoteUrl: sherlockDbUrl,
  );
  if (rawDb is! Map<String, dynamic>) {
    onProgress?.call(
      percent: endPct,
      message: 'Sherlock DB unavailable',
      log: const ScanLogEntry('[!] Could not load Sherlock database.', 'err'),
    );
    return const [];
  }

  final entries = <MapEntry<String, Map<String, dynamic>>>[];
  for (final e in rawDb.entries) {
    if (e.key == r'$schema' || e.value is! Map) continue;
    final norm = e.key.toLowerCase().replaceAll(' ', '').replaceAll('.', '');
    if (skipNormalizedNames.contains(norm)) continue;
    final spec = Map<String, dynamic>.from(e.value as Map);
    final url = (spec['url'] ?? '').toString();
    if (!url.contains('{}')) continue;
    final regexStr = spec['regexCheck']?.toString();
    if (regexStr != null && regexStr.isNotEmpty) {
      try {
        if (!RegExp(regexStr).hasMatch(username)) continue;
      } catch (_) {}
    }
    entries.add(MapEntry(e.key, spec));
  }

  onProgress?.call(
    percent: startPct + 1,
    message: 'Sherlock: scanning ${entries.length} sites...',
    log: ScanLogEntry('[*] Sherlock loaded: ${entries.length} sites', 'info'),
  );

  final encoded = Uri.encodeComponent(username);
  final rawResults = await runWorkerPool<
      MapEntry<String, Map<String, dynamic>>, ScanResult?>(
    items: entries,
    concurrency: 24,
    cancelToken: cancelToken,
    task: (entry) async {
      final name = entry.key;
      final spec = entry.value;
      final profileUrl = (spec['url'] ?? '').toString().replaceAll('{}', encoded);
      final probeUrl = ((spec['urlProbe'] ?? spec['url']) ?? '')
          .toString()
          .replaceAll('{}', encoded);
      final errorType = (spec['errorType'] ?? 'status_code').toString();
      final needBody = errorType == 'message';
      final followRedirects = errorType != 'response_url';

      try {
        final reply = await reconHttpRequest(
          client,
          probeUrl,
          timeout: const Duration(seconds: 8),
          readBody: needBody,
          followRedirects: followRedirects,
        );

        bool found = false;
        if (errorType == 'status_code') {
          found = reply.statusCode >= 200 && reply.statusCode < 300;
        } else if (errorType == 'message') {
          if (reply.statusCode >= 200 && reply.statusCode < 300) {
            final errMsg = spec['errorMsg'];
            final errList = errMsg is List
                ? errMsg.map((x) => x.toString()).toList()
                : errMsg != null
                    ? [errMsg.toString()]
                    : const <String>[];
            final hasError = errList.any(
              (m) => m.isNotEmpty && reply.body.contains(m),
            );
            found = !hasError;
          }
        } else if (errorType == 'response_url') {
          found = reply.statusCode >= 200 && reply.statusCode < 300;
        }

        return ScanResult(
          platform: name,
          category: 'Sherlock',
          profileUrl: profileUrl,
          exists: found,
          confidence: found ? 76 : 70,
          source: 'sherlock',
          statusCode: reply.statusCode,
        );
      } catch (_) {
        return null;
      }
    },
    onItemDone: (done, total, r) {
      final pct = startPct + ((done / total) * (endPct - startPct)).round();
      ScanLogEntry? entry;
      if (r != null && r.exists == true) {
        entry = ScanLogEntry('[+] [Sherlock] ${r.platform} -> ${r.profileUrl}', 'found');
      }
      if (entry != null || done % 25 == 0 || done == total) {
        onProgress?.call(
          percent: pct,
          message: 'Sherlock: $done/$total',
          log: entry,
        );
      }
    },
  );

  return rawResults.whereType<ScanResult>().toList();
}

/// Native Maigret engine (ranked sites from soxoj/maigret data.json).
Future<List<ScanResult>> runMaigretNative(
  HttpClient client,
  String username, {
  required int maxSites, // 0 = all active
  required ScanCancelToken cancelToken,
  required int startPct,
  required int endPct,
  ScanProgressCallback? onProgress,
}) async {
  onProgress?.call(
    percent: startPct,
    message: 'Maigret: loading ranked database...',
    log: ScanLogEntry(
      '--- Maigret Engine (${maxSites == 0 ? "All Active" : "Top $maxSites"} ranked) ---',
      'info',
    ),
  );

  final rawDb = await loadCachedJsonDataset(
    client,
    cacheFilename: 'maigret-data.json',
    remoteUrl: maigretDbUrl,
    timeout: const Duration(seconds: 45),
  );
  if (rawDb is! Map<String, dynamic> || rawDb['sites'] is! Map) {
    onProgress?.call(
      percent: endPct,
      message: 'Maigret DB unavailable',
      log: const ScanLogEntry('[!] Could not load Maigret database.', 'err'),
    );
    return const [];
  }

  final sitesMap = Map<String, dynamic>.from(rawDb['sites'] as Map);
  final candidates = <_MaigretCandidate>[];

  for (final e in sitesMap.entries) {
    if (e.value is! Map) continue;
    final spec = Map<String, dynamic>.from(e.value as Map);
    if (spec['disabled'] == true) continue;
    final checkType = spec['checkType']?.toString();
    if (checkType != 'status_code' &&
        checkType != 'message' &&
        checkType != 'response_url') {
      continue;
    }
    final url = (spec['url'] ?? '').toString();
    if (!url.contains('{username}')) continue;
    final regexStr = spec['regexCheck']?.toString();
    if (regexStr != null && regexStr.isNotEmpty) {
      try {
        if (!RegExp(regexStr).hasMatch(username)) continue;
      } catch (_) {}
    }
    final rankRaw = spec['alexaRank'];
    final rank = rankRaw is int ? rankRaw : 999999999;
    candidates.add(_MaigretCandidate(name: e.key, spec: spec, rank: rank));
  }

  candidates.sort((a, b) => a.rank.compareTo(b.rank));
  final selected = maxSites > 0 && candidates.length > maxSites
      ? candidates.sublist(0, maxSites)
      : candidates;

  onProgress?.call(
    percent: startPct + 1,
    message: 'Maigret: scanning ${selected.length} ranked sites...',
    log: ScanLogEntry(
      '[*] Maigret loaded: ${selected.length} active sites (of ${candidates.length} active / ${sitesMap.length} total)',
      'info',
    ),
  );

  final encoded = Uri.encodeComponent(username);
  final rawResults = await runWorkerPool<_MaigretCandidate, ScanResult?>(
    items: selected,
    concurrency: 26,
    cancelToken: cancelToken,
    task: (cand) async {
      final spec = cand.spec;
      final profileUrl =
          (spec['url'] ?? '').toString().replaceAll('{username}', encoded);
      final probeUrl = ((spec['urlProbe'] ?? spec['url']) ?? '')
          .toString()
          .replaceAll('{username}', encoded);
      final checkType = spec['checkType'].toString();
      final needBody = checkType == 'message';
      final followRedirects = checkType != 'response_url';

      Map<String, String>? customHeaders;
      if (spec['headers'] is Map) {
        customHeaders = {};
        (spec['headers'] as Map).forEach((k, v) {
          customHeaders![k.toString()] = v.toString();
        });
      }

      try {
        final reply = await reconHttpRequest(
          client,
          probeUrl,
          headers: customHeaders,
          timeout: const Duration(seconds: 7),
          readBody: needBody,
          followRedirects: followRedirects,
        );

        bool found = false;
        if (checkType == 'status_code') {
          found = reply.statusCode >= 200 && reply.statusCode < 300;
        } else if (checkType == 'response_url') {
          found = reply.statusCode >= 200 && reply.statusCode < 300;
        } else if (checkType == 'message') {
          if (reply.statusCode >= 200 && reply.statusCode < 300) {
            final presence = (spec['presenseStrs'] as List?)
                    ?.map((x) => x.toString())
                    .where((s) => s.isNotEmpty)
                    .toList() ??
                const <String>[];
            final absence = (spec['absenceStrs'] as List?)
                    ?.map((x) => x.toString())
                    .where((s) => s.isNotEmpty)
                    .toList() ??
                const <String>[];
            final hasAbsence = absence.any((s) => reply.body.contains(s));
            final hasPresence =
                presence.isEmpty || presence.any((s) => reply.body.contains(s));
            found = !hasAbsence && hasPresence;
          }
        }

        final tags = (spec['tags'] as List?)
                ?.map((x) => x.toString())
                .where((s) => s.isNotEmpty)
                .toList() ??
            const <String>[];
        final cat = tags.isNotEmpty
            ? tags.first[0].toUpperCase() + tags.first.substring(1)
            : 'Maigret';

        return ScanResult(
          platform: cand.name,
          category: cat,
          profileUrl: profileUrl,
          exists: found,
          confidence: found ? 80 : 70,
          source: 'maigret',
          statusCode: reply.statusCode,
          info: cand.rank < 999999999 ? {'rank': cand.rank} : null,
        );
      } catch (_) {
        return null;
      }
    },
    onItemDone: (done, total, r) {
      final pct = startPct + ((done / total) * (endPct - startPct)).round();
      ScanLogEntry? entry;
      if (r != null && r.exists == true) {
        entry = ScanLogEntry('[+] [Maigret] ${r.platform} -> ${r.profileUrl}', 'found');
      }
      if (entry != null || done % 30 == 0 || done == total) {
        onProgress?.call(
          percent: pct,
          message: 'Maigret: $done/$total',
          log: entry,
        );
      }
    },
  );

  return rawResults.whereType<ScanResult>().toList();
}

/// Native Blackbird email-data.json + Holehe-style email registration checks.
Future<List<ScanResult>> runBlackbirdAndHoleheEmailNative(
  HttpClient client,
  String email, {
  required ScanCancelToken cancelToken,
  required int startPct,
  required int endPct,
  ScanProgressCallback? onProgress,
}) async {
  onProgress?.call(
    percent: startPct,
    message: 'Blackbird + Holehe: checking email registrations...',
    log: const ScanLogEntry(
      '--- Blackbird & Holehe Email Engine ---',
      'info',
    ),
  );

  final results = <ScanResult>[];
  final rawDb = await loadCachedJsonDataset(
    client,
    cacheFilename: 'blackbird-email-data.json',
    remoteUrl: blackbirdEmailDbUrl,
  );

  final sites = <Map<String, dynamic>>[];
  if (rawDb is Map && rawDb['sites'] is List) {
    for (final item in rawDb['sites'] as List) {
      if (item is Map) sites.add(Map<String, dynamic>.from(item));
    }
  }

  if (sites.isNotEmpty) {
    final bbResults = await runWorkerPool<Map<String, dynamic>, ScanResult?>(
      items: sites,
      concurrency: 8,
      cancelToken: cancelToken,
      task: (site) => _checkBlackbirdEmailSite(client, site, email),
      onItemDone: (done, total, r) {
        final pct = startPct + ((done / total) * (endPct - startPct)).round();
        ScanLogEntry? entry;
        if (r != null && r.exists == true) {
          entry = ScanLogEntry(
            '[+] [Blackbird] ${r.platform} -> ${r.profileUrl}',
            'found',
          );
        }
        onProgress?.call(
          percent: pct,
          message: 'Blackbird Email: $done/$total',
          log: entry,
        );
      },
    );
    results.addAll(bbResults.whereType<ScanResult>());
  }

  // Additional Holehe-style native email checks (WordPress, Imgur, XposedOrNot)
  if (!cancelToken.isCancelled) {
    final holeheExtra = await _runHoleheExtraChecks(client, email);
    for (final r in holeheExtra) {
      results.add(r);
      if (r.exists == true) {
        onProgress?.call(
          percent: endPct,
          message: 'Holehe: ${r.platform}',
          log: ScanLogEntry('[+] [Holehe] ${r.platform} -> ${r.profileUrl}', 'found'),
        );
      }
    }
  }

  return results;
}

Future<ScanResult?> _checkBlackbirdEmailSite(
  HttpClient client,
  Map<String, dynamic> site,
  String email,
) async {
  final name = (site['name'] ?? 'Unknown').toString();
  final template = (site['uri_check'] ?? '').toString();
  if (template.isEmpty) return null;

  var account = email.trim().toLowerCase();
  final op = site['input_operation']?.toString().toLowerCase();
  if (op == 'hash-sha256') {
    account = computeSha256Hex(account);
  } else if (op == 'hash-md5') {
    account = computeMd5Hex(account);
  }

  final method = (site['method'] ?? 'GET').toString().toUpperCase();
  final uri = template.replaceAll('{account}', Uri.encodeComponent(account));

  Map<String, String>? headers;
  if (site['headers'] is Map) {
    headers = {};
    (site['headers'] as Map).forEach((k, v) {
      headers![k.toString()] = v.toString().replaceAll('{account}', account);
    });
  }

  Object? payload;
  final rawData = site['data'];
  if (rawData != null) {
    if (rawData is String) {
      payload = rawData.replaceAll('{account}', account);
    } else {
      final replaced = jsonEncode(rawData).replaceAll('{account}', account);
      payload = jsonDecode(replaced);
    }
  }

  try {
    final reply = await reconHttpRequest(
      client,
      uri,
      method: method,
      headers: headers,
      bodyPayload: payload,
      timeout: const Duration(seconds: 9),
      readBody: true,
    );

    final eCode = site['e_code'] is int ? site['e_code'] as int : 200;
    final mCode = site['m_code'] is int ? site['m_code'] as int : 404;
    final eStr = (site['e_string'] ?? '').toString();
    final mStr = (site['m_string'] ?? '').toString();

    var found = false;
    if (reply.statusCode == eCode) {
      found = eStr.isNotEmpty ? reply.body.contains(eStr) : true;
    }
    if (mStr.isNotEmpty && reply.body.contains(mStr)) {
      found = false;
    }
    if (reply.statusCode == mCode && eStr.isEmpty) {
      found = false;
    }

    final info = <String, dynamic>{};
    if (found && site['metadata'] is List) {
      try {
        final parsed = jsonDecode(reply.body);
        for (final meta in site['metadata'] as List) {
          if (meta is! Map) continue;
          if ((meta['schema'] ?? '').toString().toUpperCase() != 'JSON') continue;
          final path = meta['path'];
          if (path is List) {
            final val = extractByPathList(parsed, path);
            if (val != null && val.toString().isNotEmpty) {
              info[(meta['name'] ?? 'meta').toString()] = val;
            }
          }
        }
      } catch (_) {}
    }

    final displayUrl = uri.startsWith('http') ? uri : 'https://$name';
    return ScanResult(
      platform: name,
      category: 'Email Registration',
      profileUrl: displayUrl,
      exists: found,
      confidence: found ? 82 : 70,
      source: 'blackbird',
      statusCode: reply.statusCode,
      info: info,
    );
  } catch (_) {
    return null;
  }
}

Future<List<ScanResult>> _runHoleheExtraChecks(
  HttpClient client,
  String email,
) async {
  final results = <ScanResult>[];
  final encoded = Uri.encodeComponent(email.trim());

  // 1. WordPress.com public availability check
  try {
    final reply = await reconHttpRequest(
      client,
      'https://public-api.wordpress.com/rest/v1.1/users/$encoded/auth-options',
      timeout: const Duration(seconds: 8),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      final exists = data is Map && data['email_verified'] != null;
      results.add(
        ScanResult(
          platform: 'WordPress.com (email)',
          category: 'Email Registration',
          profileUrl: 'https://wordpress.com',
          exists: exists,
          confidence: exists ? 84 : 78,
          source: 'holehe',
          statusCode: reply.statusCode,
        ),
      );
    } else if (reply.statusCode == 404) {
      results.add(
        ScanResult(
          platform: 'WordPress.com (email)',
          category: 'Email Registration',
          profileUrl: 'https://wordpress.com',
          exists: false,
          confidence: 80,
          source: 'holehe',
          statusCode: 404,
        ),
      );
    }
  } catch (_) {}

  // 2. Duolingo public email lookup
  try {
    final reply = await reconHttpRequest(
      client,
      'https://www.duolingo.com/2017-06-30/users?email=$encoded',
      timeout: const Duration(seconds: 8),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      final users = data is Map ? data['users'] : null;
      if (users is List && users.isNotEmpty && users.first is Map) {
        final u = users.first as Map;
        final uname = (u['username'] ?? '').toString();
        results.add(
          ScanResult(
            platform: 'Duolingo (email)',
            category: 'Email Registration',
            profileUrl: uname.isNotEmpty
                ? 'https://www.duolingo.com/profile/$uname'
                : 'https://www.duolingo.com',
            exists: true,
            confidence: 88,
            source: 'holehe',
            statusCode: 200,
            info: {
              if (uname.isNotEmpty) 'username': uname,
              if (u['name'] != null) 'name': u['name'],
            },
          ),
        );
      } else {
        results.add(
          ScanResult(
            platform: 'Duolingo (email)',
            category: 'Email Registration',
            profileUrl: 'https://www.duolingo.com',
            exists: false,
            confidence: 82,
            source: 'holehe',
            statusCode: 200,
          ),
        );
      }
    }
  } catch (_) {}

  // 3. Mozilla Firefox Accounts status check
  try {
    final reply = await reconHttpRequest(
      client,
      'https://api.accounts.firefox.com/v1/account/status',
      method: 'POST',
      bodyPayload: {'email': email.trim()},
      timeout: const Duration(seconds: 8),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      final exists = data is Map && data['exists'] == true;
      results.add(
        ScanResult(
          platform: 'Firefox Accounts (email)',
          category: 'Email Registration',
          profileUrl: 'https://accounts.firefox.com',
          exists: exists,
          confidence: 88,
          source: 'holehe',
          statusCode: 200,
        ),
      );
    }
  } catch (_) {}

  return results;
}

/// Native Passive SpiderFoot-style OSINT Engine:
/// - DNS-over-HTTPS (A, AAAA, MX, NS, TXT / SPF / DMARC)
/// - RDAP / WHOIS (domain & IP)
/// - IP Geo / ASN (ipwho.is)
/// - Certificate Transparency subdomains (crt.sh)
/// - Wayback Machine CDX archive check
/// - Free Email Breach Check (XposedOrNot) + Optional HIBP / Hunter.io API keys
/// - Phone E.164 country/structure analysis
Future<List<ScanResult>> runSpiderFootPassiveNative(
  HttpClient client,
  String target,
  String inputType, {
  required ApiKeysConfig apiKeys,
  required ScanCancelToken cancelToken,
  required int startPct,
  required int endPct,
  ScanProgressCallback? onProgress,
}) async {
  onProgress?.call(
    percent: startPct,
    message: 'SpiderFoot Passive: running $inputType intelligence...',
    log: ScanLogEntry(
      '--- SpiderFoot Passive OSINT ($inputType) ---',
      'info',
    ),
  );

  final results = <ScanResult>[];
  void emit(ScanResult r) {
    results.add(r);
    if (r.exists == true) {
      onProgress?.call(
        percent: ((startPct + endPct) / 2).round(),
        message: 'SpiderFoot: ${r.platform}',
        log: ScanLogEntry('[+] [SpiderFoot] ${r.platform} -> ${r.profileUrl}', 'found'),
      );
    }
  }

  if (cancelToken.isCancelled) return results;

  if (inputType == 'email') {
    final domain = target.split('@').last.trim().toLowerCase();
    // 1. Free breach lookup via XposedOrNot
    await _checkXposedOrNot(client, target, emit);
    // 2. Optional HIBP API (if key configured)
    if (apiKeys.hibpApiKey.trim().isNotEmpty) {
      await _checkHibpApi(client, target, apiKeys.hibpApiKey.trim(), emit);
    }
    // 3. Optional Hunter.io email verifier (if key configured)
    if (apiKeys.hunterApiKey.trim().isNotEmpty) {
      await _checkHunterApi(client, target, apiKeys.hunterApiKey.trim(), emit);
    }
    // 4. Email domain DNS (MX, SPF, DMARC) + RDAP
    await _runDomainDnsAndRdap(client, domain, emit);
  } else if (inputType == 'domain' || inputType == 'url') {
    final host = _extractHost(target);
    if (host.isNotEmpty) {
      await _runDomainDnsAndRdap(client, host, emit);
      await _checkCrtSh(client, host, emit);
      await _checkWayback(client, host, emit);
    }
  } else if (inputType == 'ip') {
    await _checkIpGeo(client, target, emit);
    await _checkIpRdap(client, target, emit);
  } else if (inputType == 'phone') {
    emit(_analyzePhoneNumber(target));
  } else if (inputType == 'username') {
    // Passive domain footprint check (<username>.github.io + Wayback)
    final ghPages = '${target.toLowerCase()}.github.io';
    try {
      final reply = await reconHttpRequest(
        client,
        'https://$ghPages',
        timeout: const Duration(seconds: 7),
        readBody: false,
      );
      if (reply.statusCode == 200) {
        emit(
          ScanResult(
            platform: 'SF:GitHub Pages',
            category: 'Passive Intel',
            profileUrl: 'https://$ghPages',
            exists: true,
            confidence: 88,
            source: 'spiderfoot-passive',
            statusCode: 200,
          ),
        );
      }
    } catch (_) {}
    await _checkWayback(client, '$target.com', emit);
  }

  onProgress?.call(
    percent: endPct,
    message: 'SpiderFoot Passive: ${results.where((r) => r.exists == true).length} intel records',
  );
  return results;
}

String _extractHost(String input) {
  try {
    final normalized =
        input.startsWith('http://') || input.startsWith('https://')
            ? input
            : 'https://$input';
    return Uri.parse(normalized).host.toLowerCase();
  } catch (_) {
    return '';
  }
}

Future<void> _checkXposedOrNot(
  HttpClient client,
  String email,
  void Function(ScanResult) emit,
) async {
  try {
    final encoded = Uri.encodeComponent(email.trim());
    final reply = await reconHttpRequest(
      client,
      'https://api.xposedornot.com/v1/check-email/$encoded',
      timeout: const Duration(seconds: 10),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      final breaches = data is Map ? data['breaches'] : null;
      if (breaches is List && breaches.isNotEmpty) {
        final flat = breaches.first is List
            ? (breaches.first as List).map((x) => x.toString()).toList()
            : breaches.map((x) => x.toString()).toList();
        emit(
          ScanResult(
            platform: 'SF:Email Breaches (XposedOrNot)',
            category: 'Breach Intel',
            profileUrl: 'https://xposedornot.com/',
            exists: true,
            confidence: 92,
            source: 'spiderfoot-passive',
            statusCode: 200,
            info: {
              'breach_count': flat.length,
              'breaches': flat.take(10).join(', '),
            },
          ),
        );
      }
    }
  } catch (_) {}
}

Future<void> _checkHibpApi(
  HttpClient client,
  String email,
  String apiKey,
  void Function(ScanResult) emit,
) async {
  try {
    final encoded = Uri.encodeComponent(email.trim());
    final reply = await reconHttpRequest(
      client,
      'https://haveibeenpwned.com/api/v3/breachedaccount/$encoded?truncateResponse=true',
      headers: {'hibp-api-key': apiKey},
      timeout: const Duration(seconds: 10),
    );
    if (reply.statusCode == 200) {
      final list = jsonDecode(reply.body);
      if (list is List && list.isNotEmpty) {
        final names = list
            .whereType<Map>()
            .map((b) => (b['Name'] ?? '').toString())
            .where((n) => n.isNotEmpty)
            .toList();
        emit(
          ScanResult(
            platform: 'SF:HaveIBeenPwned',
            category: 'Breach Intel',
            profileUrl: 'https://haveibeenpwned.com/',
            exists: true,
            confidence: 96,
            source: 'spiderfoot-passive',
            statusCode: 200,
            info: {
              'breach_count': names.length,
              'breaches': names.take(12).join(', '),
            },
          ),
        );
      }
    }
  } catch (_) {}
}

Future<void> _checkHunterApi(
  HttpClient client,
  String email,
  String apiKey,
  void Function(ScanResult) emit,
) async {
  try {
    final encoded = Uri.encodeComponent(email.trim());
    final reply = await reconHttpRequest(
      client,
      'https://api.hunter.io/v2/email-verifier?email=$encoded&api_key=${Uri.encodeComponent(apiKey)}',
      timeout: const Duration(seconds: 10),
    );
    if (reply.statusCode == 200) {
      final decoded = jsonDecode(reply.body);
      final data = decoded is Map ? decoded['data'] : null;
      if (data is Map) {
        emit(
          ScanResult(
            platform: 'SF:Hunter.io Email Verify',
            category: 'Passive Intel',
            profileUrl: 'https://hunter.io/',
            exists: true,
            confidence: 90,
            source: 'spiderfoot-passive',
            statusCode: 200,
            info: {
              if (data['status'] != null) 'status': data['status'],
              if (data['score'] != null) 'score': data['score'],
              if (data['disposable'] != null) 'disposable': data['disposable'],
              if (data['webmail'] != null) 'webmail': data['webmail'],
            },
          ),
        );
      }
    }
  } catch (_) {}
}

Future<List<String>> _dohQuery(
  HttpClient client,
  String name,
  String type,
) async {
  try {
    final reply = await reconHttpRequest(
      client,
      'https://dns.google/resolve?name=${Uri.encodeComponent(name)}&type=$type',
      timeout: const Duration(seconds: 8),
    );
    if (reply.statusCode != 200) return const [];
    final data = jsonDecode(reply.body);
    final answers = data is Map ? data['Answer'] : null;
    if (answers is! List) return const [];
    return answers
        .whereType<Map>()
        .map((a) => (a['data'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toList();
  } catch (_) {
    return const [];
  }
}

Future<void> _runDomainDnsAndRdap(
  HttpClient client,
  String domain,
  void Function(ScanResult) emit,
) async {
  final aRecs = await _dohQuery(client, domain, 'A');
  final mxRecs = await _dohQuery(client, domain, 'MX');
  final nsRecs = await _dohQuery(client, domain, 'NS');
  final txtRecs = await _dohQuery(client, domain, 'TXT');
  final dmarcRecs = await _dohQuery(client, '_dmarc.$domain', 'TXT');

  final spf = txtRecs.where((t) => t.toLowerCase().contains('v=spf1')).toList();
  if (aRecs.isNotEmpty || mxRecs.isNotEmpty || nsRecs.isNotEmpty) {
    emit(
      ScanResult(
        platform: 'SF:DNS Records ($domain)',
        category: 'Passive Intel',
        profileUrl: 'https://dns.google/query?name=$domain',
        exists: true,
        confidence: 95,
        source: 'spiderfoot-passive',
        statusCode: 200,
        info: {
          if (aRecs.isNotEmpty) 'A': aRecs.take(4).join(', '),
          if (mxRecs.isNotEmpty) 'MX': mxRecs.take(3).join(', '),
          if (nsRecs.isNotEmpty) 'NS': nsRecs.take(3).join(', '),
          if (spf.isNotEmpty) 'SPF': spf.first,
          if (dmarcRecs.isNotEmpty) 'DMARC': dmarcRecs.first,
        },
      ),
    );
  }

  // RDAP / WHOIS
  try {
    final reply = await reconHttpRequest(
      client,
      'https://rdap.org/domain/${Uri.encodeComponent(domain)}',
      timeout: const Duration(seconds: 9),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      if (data is Map) {
        final info = <String, dynamic>{};
        if (data['ldhName'] != null) info['domain'] = data['ldhName'];
        if (data['status'] is List) {
          info['status'] = (data['status'] as List).take(3).join(', ');
        }
        if (data['events'] is List) {
          for (final ev in data['events'] as List) {
            if (ev is Map && ev['eventAction'] != null && ev['eventDate'] != null) {
              final act = ev['eventAction'].toString();
              if (act == 'registration' || act == 'expiration') {
                info[act] = formatTimestamp(ev['eventDate']);
              }
            }
          }
        }
        if (info.isNotEmpty) {
          emit(
            ScanResult(
              platform: 'SF:WHOIS/RDAP ($domain)',
              category: 'Passive Intel',
              profileUrl: 'https://rdap.org/domain/$domain',
              exists: true,
              confidence: 94,
              source: 'spiderfoot-passive',
              statusCode: 200,
              info: info,
            ),
          );
        }
      }
    }
  } catch (_) {}

  // GeoIP for first A record
  if (aRecs.isNotEmpty && RegExp(r'^(\d{1,3}\.){3}\d{1,3}$').hasMatch(aRecs.first)) {
    await _checkIpGeo(client, aRecs.first, emit);
  }
}

Future<void> _checkIpGeo(
  HttpClient client,
  String ip,
  void Function(ScanResult) emit,
) async {
  try {
    final reply = await reconHttpRequest(
      client,
      'https://ipwho.is/${Uri.encodeComponent(ip)}',
      timeout: const Duration(seconds: 9),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      if (data is Map && data['success'] == true) {
        final conn = data['connection'] is Map ? data['connection'] as Map : const {};
        emit(
          ScanResult(
            platform: 'SF:IP Geo/ASN ($ip)',
            category: 'Passive Intel',
            profileUrl: 'https://ipwho.is/$ip',
            exists: true,
            confidence: 94,
            source: 'spiderfoot-passive',
            statusCode: 200,
            info: {
              if (data['country'] != null) 'country': data['country'],
              if (data['city'] != null) 'city': data['city'],
              if (conn['asn'] != null) 'asn': 'AS${conn['asn']}',
              if (conn['isp'] != null) 'isp': conn['isp'],
              if (conn['org'] != null) 'org': conn['org'],
            },
          ),
        );
      }
    }
  } catch (_) {}
}

Future<void> _checkIpRdap(
  HttpClient client,
  String ip,
  void Function(ScanResult) emit,
) async {
  try {
    final reply = await reconHttpRequest(
      client,
      'https://rdap.org/ip/${Uri.encodeComponent(ip)}',
      timeout: const Duration(seconds: 9),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      if (data is Map) {
        emit(
          ScanResult(
            platform: 'SF:IP RDAP ($ip)',
            category: 'Passive Intel',
            profileUrl: 'https://rdap.org/ip/$ip',
            exists: true,
            confidence: 92,
            source: 'spiderfoot-passive',
            statusCode: 200,
            info: {
              if (data['name'] != null) 'network': data['name'],
              if (data['handle'] != null) 'handle': data['handle'],
              if (data['country'] != null) 'country': data['country'],
              if (data['startAddress'] != null && data['endAddress'] != null)
                'range': '${data['startAddress']} - ${data['endAddress']}',
            },
          ),
        );
      }
    }
  } catch (_) {}
}

Future<void> _checkCrtSh(
  HttpClient client,
  String domain,
  void Function(ScanResult) emit,
) async {
  try {
    final reply = await reconHttpRequest(
      client,
      'https://crt.sh/?q=%25.${Uri.encodeComponent(domain)}&output=json',
      timeout: const Duration(seconds: 12),
      maxBytes: 512 * 1024,
    );
    if (reply.statusCode == 200 && reply.body.trim().startsWith('[')) {
      final list = jsonDecode(reply.body);
      if (list is List && list.isNotEmpty) {
        final subs = <String>{};
        for (final item in list) {
          if (item is! Map) continue;
          final nv = (item['name_value'] ?? '').toString();
          for (final line in nv.split('\n')) {
            final clean = line.trim().toLowerCase();
            if (clean.isNotEmpty && !clean.startsWith('*')) subs.add(clean);
          }
          if (subs.length >= 25) break;
        }
        if (subs.isNotEmpty) {
          emit(
            ScanResult(
              platform: 'SF:Cert Transparency ($domain)',
              category: 'Passive Intel',
              profileUrl: 'https://crt.sh/?q=%25.$domain',
              exists: true,
              confidence: 93,
              source: 'spiderfoot-passive',
              statusCode: 200,
              info: {
                'subdomains_found': subs.length,
                'sample': subs.take(8).join(', '),
              },
            ),
          );
        }
      }
    }
  } catch (_) {}
}

Future<void> _checkWayback(
  HttpClient client,
  String domainOrUrl,
  void Function(ScanResult) emit,
) async {
  try {
    final reply = await reconHttpRequest(
      client,
      'https://archive.org/wayback/available?url=${Uri.encodeComponent(domainOrUrl)}',
      timeout: const Duration(seconds: 9),
    );
    if (reply.statusCode == 200) {
      final data = jsonDecode(reply.body);
      final closest = extractNested(data, 'archived_snapshots.closest');
      if (closest is Map && closest['available'] == true) {
        emit(
          ScanResult(
            platform: 'SF:Wayback Machine ($domainOrUrl)',
            category: 'Archives',
            profileUrl: (closest['url'] ?? 'https://web.archive.org').toString(),
            exists: true,
            confidence: 90,
            source: 'spiderfoot-passive',
            statusCode: 200,
            info: {
              if (closest['timestamp'] != null) 'snapshot': closest['timestamp'],
              if (closest['status'] != null) 'http_status': closest['status'],
            },
          ),
        );
      }
    }
  } catch (_) {}
}

ScanResult _analyzePhoneNumber(String phone) {
  final digits = phone.replaceAll(RegExp(r'[^\d+]'), '');
  const codes = {
    '+1': 'US / Canada (NANP)',
    '+44': 'United Kingdom',
    '+91': 'India',
    '+61': 'Australia',
    '+49': 'Germany',
    '+33': 'France',
    '+81': 'Japan',
    '+55': 'Brazil',
    '+52': 'Mexico',
    '+34': 'Spain',
    '+39': 'Italy',
    '+7': 'Russia / Kazakhstan',
  };
  String region = 'International / Local';
  for (final entry in codes.entries) {
    if (digits.startsWith(entry.key)) {
      region = entry.value;
      break;
    }
  }
  return ScanResult(
    platform: 'SF:Phone Analysis',
    category: 'Passive Intel',
    profileUrl: 'https://www.google.com/search?q=%22${Uri.encodeComponent(phone)}%22',
    exists: true,
    confidence: 85,
    source: 'spiderfoot-passive',
    info: {
      'normalized': digits,
      'digit_count': digits.replaceAll('+', '').length,
      'region': region,
    },
  );
}

class _MaigretCandidate {
  final String name;
  final Map<String, dynamic> spec;
  final int rank;
  const _MaigretCandidate({
    required this.name,
    required this.spec,
    required this.rank,
  });
}
