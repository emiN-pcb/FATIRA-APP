import 'dart:convert';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

class GuncellemeBilgisi {
  final String yeniSurum;
  final String indirmeUrl;
  final String notlar;

  GuncellemeBilgisi({required this.yeniSurum, required this.indirmeUrl, required this.notlar});
}

/// GitHub Releases üzerinden otomatik yeni sürüm kontrolü yapar.
class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<GuncellemeBilgisi?> kontrolEt() async {
    try {
      final uri = Uri.parse('https://api.github.com/repos/${AppConfig.githubRepo}/releases/latest');
      final resp = await http.get(uri, headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final tag = (data['tag_name']?.toString() ?? '').replaceFirst(RegExp(r'^[vV]'), '');
      final htmlUrl = data['html_url']?.toString() ?? '';
      final body = data['body']?.toString() ?? 'Yeni sürüm indirilebilir.';

      // Android'de Release içinde .apk dosyası varsa doğrudan APK indirme linkini al
      String hedefUrl = htmlUrl;
      if (_isAndroid && data['assets'] is List) {
        for (final asset in (data['assets'] as List)) {
          if (asset is Map) {
            final ad = (asset['name']?.toString() ?? '').toLowerCase();
            final dl = asset['browser_download_url']?.toString() ?? '';
            if (ad.endsWith('.apk') && dl.isNotEmpty) {
              hedefUrl = dl;
              break;
            }
          }
        }
      }

      if (tag.isNotEmpty && hedefUrl.isNotEmpty && _dahaYeniMi(tag, AppConfig.appVersion)) {
        return GuncellemeBilgisi(yeniSurum: tag, indirmeUrl: hedefUrl, notlar: body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  bool _dahaYeniMi(String remote, String local) {
    final r = remote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final l = local.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (int i = 0; i < 3; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }

  Future<bool> guncellemeSayfasiniAc(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (ok) return true;
    } catch (_) {}
    try {
      return await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {
      return false;
    }
  }
}
