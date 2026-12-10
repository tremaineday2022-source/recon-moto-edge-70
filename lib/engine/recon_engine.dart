import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'external_engines.dart';
import 'http_utils.dart';
import 'models.dart';
import 'platforms.dart';

export 'models.dart';

class ReconEngine {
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
      final reply = await reconHttpRequest(
        client,
        url,
        timeout: const Duration(seconds: 12),
        readBody: needBody,
      );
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
        ? computeMd5Hex(email.toLowerCase().trim())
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
      final reply = await reconHttpRequest(client, url, readBody: true);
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
      final msg = e.toString();
      r.error = msg.length > 100 ? msg.substring(0, 100) : msg;
    }
    return r;
  }

  Future<ScanResult?> _checkWmnSite(
    HttpClient client,
    Map<String, dynamic> site,
    String username,
    Map<String, dynamic>? bbMetaSites,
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
      final hasMeta = bbMetaSites != null && bbMetaSites.containsKey(name);
      final needBody = eString.isNotEmpty || mString.isNotEmpty || hasMeta;
      final reply = await reconHttpRequest(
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

      // Apply Blackbird metadata extractors if available for this site
      if (found && hasMeta && bbMetaSites[name] is List) {
        try {
          final parsed = jsonDecode(reply.body);
          for (final meta in bbMetaSites[name] as List) {
            if (meta is! Map) continue;
            if ((meta['schema'] ?? '').toString().toUpperCase() != 'JSON') {
              continue;
            }
            if (meta['path'] is List) {
              final val = extractByPathList(parsed, meta['path'] as List);
              if (val != null && val.toString().isNotEmpty) {
                r.info[(meta['name'] ?? 'meta').toString()] = val;
              }
            }
          }
        } catch (_) {}
      }
      return r;
    } catch (_) {
      return null;
    }
  }

  Future<ScanReport> fullScan(
    String rawTarget, {
    ScanConfig config = const ScanConfig(),
    ScanCancelToken? cancelToken,
    ScanProgressCallback? onProgress,
  }) async {
    final token = cancelToken ?? ScanCancelToken();
    final target = rawTarget.trim();
    final inputType = detectInputType(target);
    final sources = <String>[];
    final allResults = <ScanResult>[];
    final client = createReconHttpClient(strictTls: config.strictTls);

    final isUsernameLike = inputType == 'username' || inputType == 'email';
    final usernameTarget =
        inputType == 'email' ? target.split('@').first : target;

    try {
      // Phase 1: Built-in Email & Platform Checks
      if (config.enableBuiltin && isUsernameLike && !token.isCancelled) {
        sources.add('RECON Built-in (54)');
        if (inputType == 'email') {
          onProgress?.call(
            percent: 2,
            message: 'Phase 1/6: Built-in email checks',
            log: const ScanLogEntry('--- Phase 1: Built-in Email Checks ---', 'info'),
          );
          sources.add('Email Built-in (3)');
          final emailRes = await runWorkerPool<PlatformSpec, ScanResult>(
            items: emailPlatforms,
            concurrency: 3,
            cancelToken: token,
            task: (spec) => _checkEmailPlatform(client, spec, target),
            onItemDone: (done, total, r) {
              if (r.exists == true) {
                onProgress?.call(
                  percent: 4,
                  message: 'Email built-in $done/$total',
                  log: ScanLogEntry('[+] ${r.platform} -> ${r.profileUrl}', 'found'),
                );
              }
            },
          );
          allResults.addAll(emailRes);
        }

        onProgress?.call(
          percent: 5,
          message: 'Phase 1/6: Built-in platforms (${builtinPlatforms.length})',
          log: ScanLogEntry(
            '--- Phase 1: Built-in Platforms (${builtinPlatforms.length}) ---',
            'info',
          ),
        );

        final builtinRes = await runWorkerPool<PlatformSpec, ScanResult>(
          items: builtinPlatforms,
          concurrency: 16,
          cancelToken: token,
          task: (spec) => _checkBuiltin(client, spec, usernameTarget),
          onItemDone: (done, total, r) {
            final pct = 5 + ((done / total) * 15).round();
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
        allResults.addAll(builtinRes);
      }

      // Phase 2: Blackbird Email + Holehe Native (for email targets)
      if (config.enableBlackbirdHolehe &&
          inputType == 'email' &&
          !token.isCancelled) {
        final emailExt = await runBlackbirdAndHoleheEmailNative(
          client,
          target,
          cancelToken: token,
          startPct: 20,
          endPct: 30,
          onProgress: onProgress,
        );
        if (emailExt.isNotEmpty) {
          sources.add('Blackbird Email + Holehe');
          allResults.addAll(emailExt);
        }
      }

      // Phase 3: WhatsMyName + Blackbird Metadata (691 sites)
      if (config.enableWhatsMyName && isUsernameLike && !token.isCancelled) {
        onProgress?.call(
          percent: 30,
          message: 'Phase 3/6: Loading WhatsMyName + Blackbird metadata...',
          log: const ScanLogEntry(
            '--- Phase 3: WhatsMyName (691) + Blackbird Metadata ---',
            'info',
          ),
        );
        final wmnRaw = await loadCachedJsonDataset(
          client,
          cacheFilename: 'wmn-data.json',
          remoteUrl: whatsMyNameUrl,
        );
        Map<String, dynamic>? bbMetaSites;
        if (config.enableBlackbirdHolehe) {
          final rawMeta = await loadCachedJsonDataset(
            client,
            cacheFilename: 'blackbird-wmn-meta.json',
            remoteUrl: blackbirdMetaDbUrl,
          );
          if (rawMeta is Map && rawMeta['sites'] is Map) {
            bbMetaSites = Map<String, dynamic>.from(rawMeta['sites'] as Map);
          }
        }

        if (wmnRaw is Map && wmnRaw['sites'] is List) {
          final builtinNames =
              builtinPlatforms.map((p) => p.name.toLowerCase()).toSet();
          final sites = <Map<String, dynamic>>[];
          for (final item in wmnRaw['sites'] as List) {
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
            percent: 32,
            message: 'WhatsMyName: scanning ${sites.length} sites...',
            log: ScanLogEntry(
              '[*] WhatsMyName loaded: ${sites.length} active sites',
              'info',
            ),
          );

          final wmnResults = await runWorkerPool<Map<String, dynamic>, ScanResult?>(
            items: sites,
            concurrency: 26,
            cancelToken: token,
            task: (site) => _checkWmnSite(client, site, usernameTarget, bbMetaSites),
            onItemDone: (done, total, r) {
              final pct = 32 + ((done / total) * 20).round();
              ScanLogEntry? entry;
              if (r != null && r.exists == true) {
                entry = ScanLogEntry('[+] [WMN] ${r.platform} -> ${r.profileUrl}', 'found');
              }
              if (entry != null || done % 25 == 0 || done == total) {
                onProgress?.call(
                  percent: pct,
                  message: 'WhatsMyName: $done/$total',
                  log: entry,
                );
              }
            },
          );
          allResults.addAll(wmnResults.whereType<ScanResult>());
        } else {
          onProgress?.call(
            percent: 52,
            message: 'WhatsMyName unavailable',
            log: const ScanLogEntry('[!] WhatsMyName dataset unavailable.', 'err'),
          );
        }
      }

      // Phase 4: Sherlock Native (481 sites)
      if (config.enableSherlock && isUsernameLike && !token.isCancelled) {
        final shResults = await runSherlockNative(
          client,
          usernameTarget,
          skipNormalizedNames: const {},
          cancelToken: token,
          startPct: 52,
          endPct: 70,
          onProgress: onProgress,
        );
        if (shResults.isNotEmpty) {
          sources.add('Sherlock (${shResults.length})');
          allResults.addAll(shResults);
        }
      }

      // Phase 5: Maigret Native (Ranked Top N / All Active)
      if (config.enableMaigret && isUsernameLike && !token.isCancelled) {
        final mgResults = await runMaigretNative(
          client,
          usernameTarget,
          maxSites: config.maigretLimit,
          cancelToken: token,
          startPct: 70,
          endPct: 88,
          onProgress: onProgress,
        );
        if (mgResults.isNotEmpty) {
          sources.add('Maigret (${mgResults.length})');
          allResults.addAll(mgResults);
        }
      }

      // Phase 6: SpiderFoot Passive Native (Email/Domain/URL/IP/Phone/Username)
      if (config.enableSpiderFootPassive && !token.isCancelled) {
        final sfResults = await runSpiderFootPassiveNative(
          client,
          target,
          inputType,
          apiKeys: config.apiKeys,
          cancelToken: token,
          startPct: 88,
          endPct: 96,
          onProgress: onProgress,
        );
        if (sfResults.isNotEmpty) {
          sources.add('SpiderFoot Passive');
          allResults.addAll(sfResults);
        }
      }

      // Finalize: Deduplication & Confidence Ranking
      onProgress?.call(
        percent: 97,
        message: 'Finalizing: Deduplication & confidence boost',
        log: const ScanLogEntry('--- Finalizing: Deduplication & Ranking ---', 'info'),
      );

      final deduped = deduplicateResults(allResults);
      final found = deduped.where((r) => r.exists == true).toList()
        ..sort((a, b) => b.confidence.compareTo(a.confidence));
      final notFound =
          deduped.where((r) => r.exists == false).map((r) => r.platform).toList();
      final errors = deduped.where((r) => r.exists == null).toList();
      final variants = isUsernameLike ? generateVariants(usernameTarget) : const <String>[];
      final xref = buildCrossRefLinks(target);

      onProgress?.call(
        percent: 100,
        message: token.isCancelled
            ? 'Cancelled (${found.length} found so far)'
            : 'Complete (${found.length} found across ${sources.length} engines)',
        log: ScanLogEntry(
          '[+] Scan finished: ${found.length} found | ${notFound.length} not found | ${errors.length} errors',
          'found',
        ),
      );

      return ScanReport(
        target: target,
        inputType: inputType,
        timestamp: DateTime.now().toIso8601String(),
        sources: sources.isEmpty ? const ['None'] : sources,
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
