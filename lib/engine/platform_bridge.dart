import 'package:flutter/services.dart';

class PlatformBridge {
  static const MethodChannel _channel = MethodChannel('com.recon.osint/platform');

  static Future<bool> openUrl(String url) async {
    try {
      final result = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> getCacheDir() async {
    try {
      return await _channel.invokeMethod<String>('getCacheDir');
    } catch (_) {
      return null;
    }
  }

  static Future<String> saveExport({
    required String filename,
    required String content,
    required String mimeType,
  }) async {
    final result = await _channel.invokeMethod<String>('saveExport', {
      'filename': filename,
      'content': content,
      'mimeType': mimeType,
    });
    return result ?? 'Downloads/RECON/$filename';
  }

  static Future<bool> shareText({
    required String subject,
    required String text,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>('shareText', {
        'subject': subject,
        'text': text,
      });
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}
