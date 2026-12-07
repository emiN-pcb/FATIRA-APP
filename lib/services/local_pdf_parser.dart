import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'ai_scanner_service.dart';
import 'db_service.dart';

/// API anahtarı olmadan, %100 cihaz içi çalışan Türkçe e-Fatura / Banka Dekontu / Gider PDF okuyucusu.
class LocalPdfParser {
  LocalPdfParser._();

  static Future<TarananBelge> pdfOku({
    required Uint8List pdfBytes,
    required String belgeTuru,
  }) async {
    String text = '';
    try {
      final doc = PdfDocument(inputBytes: pdfBytes);
      final extractor = PdfTextExtractor(doc);
      text = extractor.extractText();
      doc.dispose();
    } catch (_) {
      throw Exception('PDF dosyası okunamadı. Şifreli veya taranmış (resim) PDF olabilir.');
    }

    final clean = text.replaceAll('\r', '\n').trim();
    if (clean.length < 15) {
      throw Exception(
        'Bu PDF dijital metin içermiyor (fotoğraf olarak taranmış PDF). Okutmak için Ayarlar\'dan ücretsiz Gemini API Anahtarı girebilirsiniz.',
      );
    }

    final tarih = _tarihCikar(clean);
    final tutar = _tutarCikar(clean);
    final plaka = _plakaCikar(clean);
    final kategori = belgeTuru == 'Gider' ? _kategoriCikar(clean) : null;
    final sirket = belgeTuru != 'Gider' ? await _sirketCikar(clean) : null;
    final aciklama = _aciklamaCikar(clean, belgeTuru);

    return TarananBelge(
      tarih: tarih,
      tutar: tutar,
      sirket: sirket,
      plaka: plaka,
      kategori: kategori,
      aciklama: aciklama,
      kaynakNotu: 'Cihaz İçi PDF Okuyucu (Ücretsiz / Anahtarsız)',
    );
  }

  static String? _tarihCikar(String text) {
    final labeled = RegExp(
      r'(?:Fatura\s*Tarihi|İşlem\s*Tarihi|Düzenleme\s*Tarihi|Belge\s*Tarihi|Valör\s*Tarihi|Tarih)\s*[:\-]?\s*(\d{2}[./-]\d{2}[./-]\d{4}|\d{4}[./-]\d{2}[./-]\d{2})',
      caseSensitive: false,
    ).firstMatch(text);
    if (labeled != null) {
      final parsed = _normalizeDate(labeled.group(1)!);
      if (parsed != null) return parsed;
    }

    final anyDate = RegExp(r'\b(\d{2}[./-]\d{2}[./-](?:20\d{2}))\b').firstMatch(text);
    if (anyDate != null) {
      return _normalizeDate(anyDate.group(1)!);
    }

    final isoDate = RegExp(r'\b(20\d{2}-\d{2}-\d{2})\b').firstMatch(text);
    if (isoDate != null) return isoDate.group(1);

    return null;
  }

  static String? _normalizeDate(String raw) {
    final parts = raw.split(RegExp(r'[./-]'));
    if (parts.length != 3) return null;
    if (parts[0].length == 4) {
      return '${parts[0]}-${parts[1].padLeft(2, '0')}-${parts[2].padLeft(2, '0')}';
    }
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null || m < 1 || m > 12 || d < 1 || d > 31) return null;
    return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
  }

  static double? _tutarCikar(String text) {
    // 1. ÖNCELİK: Tevkifatlı nakliye e-Faturalarında her zaman 'Ödenecek Tutar' esastır!
    final priorityPatterns = [
      RegExp(r'Ödenecek\s*Tutar\s*[:\-]?\s*(?:TL|TRY|₺)?\s*([\d.,]+)', caseSensitive: false),
      RegExp(r'(?:İşlem\s*Tutarı|Havale\s*Tutarı|EFT\s*Tutarı|FAST\s*Tutarı|Ödenen\s*Tutar|Net\s*Tutar)\s*[:\-]?\s*(?:TL|TRY|₺)?\s*([\d.,]+)', caseSensitive: false),
      RegExp(r'(?:Genel\s*Toplam|Vergiler\s*Dahil\s*Toplam\s*Tutar|Toplam\s*Tutar|Tutar)\s*[:\-]?\s*(?:TL|TRY|₺)?\s*([\d.,]+)', caseSensitive: false),
      RegExp(r'([\d]{1,3}(?:\.[\d]{3})+,\d{2})\s*(?:TL|TRY|₺)', caseSensitive: false),
      RegExp(r'([\d]+,\d{2})\s*(?:TL|TRY|₺)', caseSensitive: false),
    ];

    for (int idx = 0; idx < priorityPatterns.length; idx++) {
      final matches = priorityPatterns[idx].allMatches(text).toList();
      if (matches.isEmpty) continue;
      // Öncelikli etiketlerde (Ödenecek Tutar, İşlem Tutarı vb.) ilk/son eşleşeni al, büyüğü zorlama!
      if (idx <= 1) {
        for (final m in matches.reversed) {
          final v = _parseTrNumber(m.group(1) ?? '');
          if (v != null && v > 0) return v;
        }
      } else {
        double? best;
        for (final m in matches) {
          final v = _parseTrNumber(m.group(1) ?? '');
          if (v != null && v > 0) {
            if (best == null || v > best) best = v;
          }
        }
        if (best != null) return best;
      }
    }
    return null;
  }

  static double? _parseTrNumber(String raw) {
    var s = raw.trim().replaceAll(RegExp(r'[^\d.,]'), '');
    if (s.isEmpty) return null;
    if (s.contains(',') && s.contains('.')) {
      if (s.lastIndexOf(',') > s.lastIndexOf('.')) {
        s = s.replaceAll('.', '').replaceAll(',', '.');
      } else {
        s = s.replaceAll(',', '');
      }
    } else if (s.contains(',')) {
      s = s.replaceAll(',', '.');
    } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
      s = s.replaceAll('.', '');
    }
    return double.tryParse(s);
  }

  static String? _plakaCikar(String text) {
    final upper = text.toUpperCase();
    final rx = RegExp(r'\b(0[1-9]|[1-7][0-9]|8[01])\s*([A-Z]{1,3})\s*(\d{2,4})\b');
    final m = rx.firstMatch(upper);
    if (m == null) return null;
    return '${m.group(1)} ${m.group(2)} ${m.group(3)}';
  }

  static String _kategoriCikar(String text) {
    final low = text.toLowerCase();
    if (low.contains('opet') ||
        low.contains('shell') ||
        low.contains('petrol ofisi') ||
        low.contains('aytemiz') ||
        low.contains('total') ||
        low.contains('motorin') ||
        low.contains('benzin') ||
        low.contains('akaryakıt') ||
        low.contains('yakıt')) {
      return 'Yakıt Gideri';
    }
    if (low.contains('hgs') || low.contains('ogs') || low.contains('köprü') || low.contains('otoyol')) {
      return 'HGS / OGS';
    }
    if (low.contains('lastik') || low.contains('rot balans') || low.contains('michelin') || low.contains('bridgestone') || low.contains('lassa')) {
      return 'Lastik';
    }
    if (low.contains('sigorta') || low.contains('kasko') || low.contains('poliçe') || low.contains('trafik')) {
      return 'Sigorta / Kasko';
    }
    return 'Bakım / Tamir';
  }

  static Future<String?> _sirketCikar(String text) async {
    // 1. Önce kayıtlı şirketlerden eşleşen var mı bak
    final kayitlilar = await DbService.instance.sirketleriGetir();
    final low = text.toLowerCase();
    for (final s in kayitlilar) {
      final ad = s.ad.trim();
      if (ad.length >= 3 && low.contains(ad.toLowerCase())) {
        return ad;
      }
    }

    // 2. Belge içindeki SAYIN / ALICI / GÖNDEREN / ÜNVAN satırından yakala
    final m = RegExp(
      r'(?:SAYIN|ALICI|GÖNDEREN|MÜŞTERİ|ÜNVAN|FİRMA\s*ADI)\s*[:\-]?\s*\n?\s*([A-ZÇĞİÖŞÜa-zçğıöşü0-9 .,&\-]{3,60})',
      caseSensitive: false,
    ).firstMatch(text);
    if (m != null) {
      final line = m.group(1)!.split('\n').first.trim();
      if (line.length >= 3 && !line.toLowerCase().contains('vergi')) {
        return line;
      }
    }
    return null;
  }

  static String _aciklamaCikar(String text, String belgeTuru) {
    final fatNo = RegExp(r'(?:Fatura\s*No|Belge\s*No|Dekont\s*No|Referans\s*No)\s*[:\-]?\s*([A-Z0-9\-]{5,24})', caseSensitive: false).firstMatch(text);
    if (fatNo != null) {
      return '$belgeTuru No: ${fatNo.group(1)}';
    }
    final acik = RegExp(r'(?:Açıklama)\s*[:\-]?\s*([^\n]{4,70})', caseSensitive: false).firstMatch(text);
    if (acik != null) {
      return acik.group(1)!.trim();
    }
    return '$belgeTuru PDF kaydı';
  }
}
