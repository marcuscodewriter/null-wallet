import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class AppUpdateService {
  static const _channel = MethodChannel('com.nulltrace.wallet/installer');
  static const _versionUrl = 'https://nulltrace.app/downloads/version.json';

  static bool isInstalling = false;

  static Future<Map<String, dynamic>?> checkForUpdate() async {
    try {
      final response = await http
          .get(Uri.parse(_versionUrl))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;

      final data = json.decode(response.body) as Map<String, dynamic>;
      final latestCode = data['versionCode'] as int;

      final info = await PackageInfo.fromPlatform();
      final currentCode = int.parse(info.buildNumber);

      if (latestCode > currentCode) return data;
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> downloadApk(
    String url, {
    int expectedBytes = 0,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${url.split('/').last}');

      if (await file.exists()) await file.delete();

      final request = http.Request('GET', Uri.parse(url));
      final streamed = await http.Client().send(request);

      final total = streamed.contentLength ?? expectedBytes;
      var received = 0;
      final sink = file.openWrite();

      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }

      await sink.close();
      return file.path;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> installApk(String filePath) async {
    try {
      isInstalling = true;
      final result = await _channel.invokeMethod('installApk', {
        'filePath': filePath,
      });
      return result == true;
    } on PlatformException {
      isInstalling = false;
      return false;
    }
  }
}
