import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;

import 'models.dart';
import 'platform_bridge.dart';

const String mobileUserAgent =
    'Mozilla/5.0 (Linux; Android 16; motorola edge 70) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

String computeMd5Hex(String input) =>
    crypto.md5.convert(utf8.encode(input)).toString();

String computeSha256Hex(String input) =>
    crypto.sha256.convert(utf8.encode(input)).toString();

class HttpReply {
  final int statusCode;
  final String body;
  final String finalUrl;
  final Map<String, String> headers;

  const HttpReply({
    required this.statusCode,
    required this.body,
    required this.finalUrl,
    this.headers = const {},
  });
}

HttpClient createReconHttpClient({required bool strictTls}) {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 9)
    ..idleTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 6
    ..userAgent = mobileUserAgent;
  if (!strictTls) {
    client.badCertificateCallback = (_, _, _) => true;
  }
  return client;
}

Future<HttpReply> reconHttpRequest(
  HttpClient client,
  String url, {
  String method = 'GET',
  Map<String, String>? headers,
  Object? bodyPayload,
  Duration timeout = const Duration(seconds: 10),
  bool readBody = true,
  bool followRedirects = true,
  int maxBytes = 256 * 1024,
}) async {
  final uri = Uri.parse(url);
  final req = await client.openUrl(method.toUpperCase(), uri).timeout(timeout);
  req.followRedirects = followRedirects;
  req.maxRedirects = 5;
  req.headers.set('User-Agent', mobileUserAgent);
  req.headers.set(
    'Accept',
    'application/json,text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  );
  req.headers.set('Accept-Language', 'en-US,en;q=0.5');

  if (headers != null) {
    for (final entry in headers.entries) {
      req.headers.set(entry.key, entry.value);
    }
  }

  if (bodyPayload != null && method.toUpperCase() != 'GET') {
    String encodedBody;
    if (bodyPayload is String) {
      encodedBody = bodyPayload;
    } else {
      encodedBody = jsonEncode(bodyPayload);
      req.headers.contentType ??= ContentType.json;
    }
    final bytes = utf8.encode(encodedBody);
    req.contentLength = bytes.length;
    req.add(bytes);
  }

  final resp = await req.close().timeout(timeout);
  final finalUrl =
      resp.redirects.isNotEmpty ? resp.redirects.last.location.toString() : url;

  final respHeaders = <String, String>{};
  resp.headers.forEach((name, values) {
    if (values.isNotEmpty) respHeaders[name.toLowerCase()] = values.join(', ');
  });

  String body = '';
  if (readBody) {
    final chunks = <int>[];
    await for (final chunk in resp.timeout(timeout)) {
      chunks.addAll(chunk);
      if (chunks.length >= maxBytes) break;
    }
    body = utf8.decode(chunks, allowMalformed: true);
  } else {
    await resp.drain<void>().timeout(const Duration(seconds: 4));
  }

  return HttpReply(
    statusCode: resp.statusCode,
    body: body,
    finalUrl: finalUrl,
    headers: respHeaders,
  );
}

Future<dynamic> loadCachedJsonDataset(
  HttpClient client, {
  required String cacheFilename,
  required String remoteUrl,
  Duration ttl = const Duration(hours: 24),
  Duration timeout = const Duration(seconds: 35),
}) async {
  File? cacheFile;
  try {
    final cacheDir = await PlatformBridge.getCacheDir();
    if (cacheDir != null && cacheDir.isNotEmpty) {
      cacheFile = File('$cacheDir/$cacheFilename');
      if (await cacheFile.exists()) {
        final stat = await cacheFile.stat();
        if (DateTime.now().difference(stat.modified) < ttl) {
          final raw = await cacheFile.readAsString();
          return jsonDecode(raw);
        }
      }
    }
  } catch (_) {}

  try {
    final uri = Uri.parse(remoteUrl);
    final req = await client.getUrl(uri).timeout(timeout);
    req.headers.set('User-Agent', mobileUserAgent);
    final resp = await req.close().timeout(timeout);
    if (resp.statusCode == 200) {
      final raw = await resp.transform(utf8.decoder).join().timeout(timeout);
      final decoded = jsonDecode(raw);
      if (cacheFile != null) {
        try {
          await cacheFile.writeAsString(raw);
        } catch (_) {}
      }
      return decoded;
    }
  } catch (_) {}

  if (cacheFile != null && await cacheFile.exists()) {
    try {
      final raw = await cacheFile.readAsString();
      return jsonDecode(raw);
    } catch (_) {}
  }
  return null;
}

Future<List<T>> runWorkerPool<I, T>({
  required List<I> items,
  required int concurrency,
  required ScanCancelToken cancelToken,
  required Future<T> Function(I item) task,
  void Function(int completed, int total, T result)? onItemDone,
}) async {
  if (items.isEmpty) return const [];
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
