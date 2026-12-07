import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'local_pdf_parser.dart';

class TarananBelge {
  final String? tarih; // YYYY-MM-DD
  final double? tutar;
  final String? sirket;
  final String? plaka;
  final String? kategori;
  final String aciklama;
  final String kaynakNotu;

  TarananBelge({
    this.tarih,
    this.tutar,
    this.sirket,
    this.plaka,
    this.kategori,
    this.aciklama = '',
    this.kaynakNotu = 'Yapay Zeka (Gemini)',
  });
}

/// Hibrit belge okuyucu:
/// - API anahtarı yoksa dijital PDF'leri ücretsiz/sınırsız cihaz içinde okur.
/// - API anahtarı varsa Gemini 2.5 Flash (kota dolarsa Flash-Lite) ile hem PDF hem fotoğraf okur.
class AiScannerService {
  AiScannerService._();
  static final AiScannerService instance = AiScannerService._();

  static const _keyApi = 'fatira_gemini_api_key';

  Future<String> apiKeyGetir() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyApi) ?? '';
    return saved.isNotEmpty ? saved : AppConfig.defaultGeminiApiKey;
  }

  Future<void> apiKeyKaydet(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyApi, key.trim());
  }

  /// [belgeTuru]: 'Fatura', 'Ödeme' veya 'Gider'
  Future<TarananBelge> belgeyiTara({
    required Uint8List imageBytes,
    required String mimeType,
    required String belgeTuru,
  }) async {
    final apiKey = await apiKeyGetir();
    final isPdf = mimeType == 'application/pdf';

    // 1. API anahtarı girilmemişse: PDF'i cihaz içinde anahtarsız oku!
    if (apiKey.isEmpty) {
      if (isPdf) {
        return LocalPdfParser.pdfOku(pdfBytes: imageBytes, belgeTuru: belgeTuru);
      }
      throw Exception(
        'Fotoğraflardan otomatik okuma için Ayarlar ekranından ücretsiz Gemini API Anahtarı girin. (Dijital PDF fatura ve dekontlar anahtarsız otomatik okunur.)',
      );
    }

    // 2. API anahtarı varsa: önce gemini-2.5-flash, kota dolarsa (429) gemini-2.5-flash-lite dene
    try {
      return await _geminiIleOku(
        apiKey: apiKey,
        model: 'gemini-2.5-flash',
        bytes: imageBytes,
        mimeType: mimeType,
        belgeTuru: belgeTuru,
      );
    } catch (e) {
      if (e.toString().contains('429')) {
        try {
          return await _geminiIleOku(
            apiKey: apiKey,
            model: 'gemini-2.5-flash-lite',
            bytes: imageBytes,
            mimeType: mimeType,
            belgeTuru: belgeTuru,
          );
        } catch (_) {
          if (isPdf) {
            return LocalPdfParser.pdfOku(pdfBytes: imageBytes, belgeTuru: belgeTuru);
          }
          rethrow;
        }
      }
      if (isPdf) {
        // PDF ise ağ/API hatasında bile kullanıcıyı mağdur etme, cihaz içi okuyucuya düş
        return LocalPdfParser.pdfOku(pdfBytes: imageBytes, belgeTuru: belgeTuru);
      }
      rethrow;
    }
  }

  Future<TarananBelge> _geminiIleOku({
    required String apiKey,
    required String model,
    required Uint8List bytes,
    required String mimeType,
    required String belgeTuru,
  }) async {
    final prompt = '''
Bu belge (fotoğraf veya PDF) bir Türkçe "$belgeTuru" belgesidir (e-fatura, banka ödeme dekontu veya yakıt/bakım fişi).
Belgeden bilgileri çıkar ve SADECE geçerli saf JSON döndür (başka hiçbir metin veya markdown yazma):
{
  "tarih": "YYYY-MM-DD formatında belge tarihi, bulunamazsa null",
  "tutar": tevkifatlı faturalarda Vergiler Dahil Toplam yerine KESİNLİKLE Ödenecek Tutar, yoksa genel toplam/ödenen net tutar (sadece ondalıklı sayı, örn 19720.00, bulunamazsa null),
  "sirket": "faturanın kesildiği veya ödemeyi gönderen şirket/kişi adı, bulunamazsa null",
  "plaka": "varsa araç plakası (örn 42 ABC 123), yoksa null",
  "kategori": "Gider belgesiyse şunlardan en uygunu: Yakıt Gideri, Bakım / Tamir, HGS / OGS, Lastik, Sigorta / Kasko; değilse null",
  "aciklama": "kısa özet (örn istasyon adı, fatura no, dekont açıklaması)"
}
''';

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );
    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inline_data': {
                'mime_type': mimeType,
                'data': base64Encode(bytes),
              }
            }
          ]
        }
      ],
      'generationConfig': {'responseMimeType': 'application/json'}
    });

    final resp = await http
        .post(uri, headers: {'Content-Type': 'application/json'}, body: body)
        .timeout(const Duration(seconds: 40));

    if (resp.statusCode >= 300) {
      throw Exception('Belge okuma servisi hatası (${resp.statusCode}). API anahtarınızı kontrol edin.');
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final candidates = data['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      throw Exception('Belgeden bilgi okunamadı, daha net bir belge deneyin.');
    }
    var rawText = candidates[0]['content']['parts'][0]['text'].toString().trim();
    rawText = rawText.replaceAll('```json', '').replaceAll('```', '').trim();
    final parsed = jsonDecode(rawText) as Map<String, dynamic>;

    return TarananBelge(
      tarih: parsed['tarih']?.toString(),
      tutar: (parsed['tutar'] as num?)?.toDouble(),
      sirket: parsed['sirket']?.toString(),
      plaka: parsed['plaka']?.toString(),
      kategori: parsed['kategori']?.toString(),
      aciklama: parsed['aciklama']?.toString() ?? '',
      kaynakNotu: 'Yapay Zeka ($model)',
    );
  }
}
