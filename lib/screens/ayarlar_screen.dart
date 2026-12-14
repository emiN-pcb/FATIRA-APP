import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_config.dart';
import '../models/models.dart';
import '../services/ai_scanner_service.dart';
import '../services/db_service.dart';
import '../services/notification_service.dart';
import '../services/sync_service.dart';
import '../services/update_service.dart';
import '../widgets/glass_widgets.dart';

class AyarlarScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  final VoidCallback onFirmaKoduDegisti;
  const AyarlarScreen({super.key, required this.onDataChanged, required this.onFirmaKoduDegisti});

  @override
  State<AyarlarScreen> createState() => _AyarlarScreenState();
}

class _AyarlarScreenState extends State<AyarlarScreen> {
  String _firmaKodu = '';
  String _sonSync = '';
  bool _kodGorunur = false;
  final _geminiKeyCtrl = TextEditingController();
  bool _calisiyor = false;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  @override
  void dispose() {
    _geminiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _yukle() async {
    final fk = (await DbService.instance.firmaKoduGetir()) ?? '';
    final ss = await SyncService.instance.sonSyncZamani();
    final gk = await AiScannerService.instance.apiKeyGetir();
    if (!mounted) return;
    setState(() {
      _firmaKodu = fk;
      _sonSync = ss;
      _geminiKeyCtrl.text = gk;
    });
  }

  void _iosAnaEkranaEkleRehberi() {
    final link = _firmaKodu.isNotEmpty ? '${AppConfig.webAppUrl}?kod=$_firmaKodu' : AppConfig.webAppUrl;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F2140),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.install_mobile_rounded, color: kGold, size: 26),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'iPhone Ana Ekrana Ekle',
                      style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'FATIRA uygulamasını App Store olmadan telefonunuza normal uygulama gibi kurmak için Safari\'de şu 3 adımı yapın:',
                style: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 13),
              ),
              const SizedBox(height: 14),
              const ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, backgroundColor: kGold, child: Text('1', style: TextStyle(color: kDeepNavy, fontWeight: FontWeight.w900))),
                title: Text('Alt menüdeki Paylaş (↑) simgesine dokunun', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              ),
              const ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, backgroundColor: kGold, child: Text('2', style: TextStyle(color: kDeepNavy, fontWeight: FontWeight.w900))),
                title: Text('Aşağı kaydırıp "Ana Ekrana Ekle (+)" seçin', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              ),
              const ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, backgroundColor: kGold, child: Text('3', style: TextStyle(color: kDeepNavy, fontWeight: FontWeight.w900))),
                title: Text('Sağ üstten "Ekle" butonuna basın', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kGold,
                        side: const BorderSide(color: kGold),
                      ),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: link));
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Safari linki kopyalandı! Safari\'ye yapıştırıp açabilirsiniz.')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Safari Linkini Kopyala'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: kEmerald),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Tamam'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _qrGoster() {
    final davetLinki = '${AppConfig.webAppUrl}?kod=$_firmaKodu';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F2140),
        title: const Text('Proje QR Kodu', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: QrImageView(
                data: davetLinki,
                version: QrVersions.auto,
                size: 210,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Text(_firmaKodu, style: const TextStyle(color: kGold, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            const SizedBox(height: 6),
            Text(
              'iPhone veya Android kamerasıyla bu QR kodu okutarak doğrudan bu projeye bağlanabilirsiniz.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Share.share('FATIRA Proje Bağlantımız (Kod: $_firmaKodu):\n$davetLinki');
            },
            child: const Text('Linki Paylaş', style: TextStyle(color: kEmeraldBright)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat', style: TextStyle(color: Colors.white70))),
        ],
      ),
    );
  }

  Future<void> _guncellemeKontrol() async {
    setState(() => _calisiyor = true);
    final info = await UpdateService.instance.kontrolEt();
    if (!mounted) return;
    setState(() => _calisiyor = false);
    if (info == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Uygulamanız güncel (v${AppConfig.appVersion}).')),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F2140),
        title: Text('Yeni Sürüm Hazır (v${info.yeniSurum})', style: const TextStyle(color: kGold)),
        content: Text(info.notlar, style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Sonra', style: TextStyle(color: Colors.white70))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kEmerald),
            onPressed: () {
              Navigator.pop(ctx);
              UpdateService.instance.guncellemeSayfasiniAc(info.indirmeUrl);
            },
            child: const Text('İndir'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (kIsWeb) ...[
                GlassCard(
                  tint: kGold,
                  borderColor: kGold,
                  child: Row(
                    children: [
                      const Icon(Icons.add_to_home_screen_rounded, color: kGold, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('iPhone / iPad Ana Ekrana Ekle', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text('Uygulama gibi tam ekran kullanın', style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: kGold, foregroundColor: kDeepNavy),
                        onPressed: _iosAnaEkranaEkleRehberi,
                        child: const Text('Kur', style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // 1. Proje Kodu (Varsayılan Gizli) + QR Kod + Eşitleme
              GlassCard(
                tint: kEmerald,
                borderColor: kEmeraldBright,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Proje / Firma Kodu & QR Paylaşım', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.25),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kGold.withOpacity(0.6)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.vpn_key_rounded, color: kGold),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _kodGorunur = !_kodGorunur),
                              child: Text(
                                _kodGorunur ? _firmaKodu : '••••••••••••',
                                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 1.5),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: _kodGorunur ? 'Kodu Gizle' : 'Kodu Göster',
                            icon: Icon(
                              _kodGorunur ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                              color: Colors.white70,
                            ),
                            onPressed: () => setState(() => _kodGorunur = !_kodGorunur),
                          ),
                          IconButton(tooltip: 'QR Göster', icon: const Icon(Icons.qr_code_2_rounded, color: kGold), onPressed: _qrGoster),
                          IconButton(
                            tooltip: 'Kopyala',
                            icon: const Icon(Icons.copy, color: Colors.white),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: _firmaKodu));
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Proje Kodu kopyalandı!')));
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _kodGorunur
                          ? 'Paylaştıktan sonra gizlemek için göz simgesine dokunun.'
                          : 'Ekran görüntüsü güvenliği için gizli • Görmek için koda veya göz simgesine dokunun.',
                      style: TextStyle(color: Colors.white.withOpacity(0.68), fontSize: 11.5),
                    ),
                    const SizedBox(height: 6),
                    Text('Son Senkronizasyon: $_sonSync', style: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 12)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: kEmerald),
                            onPressed: _calisiyor
                                ? null
                                : () async {
                                    setState(() => _calisiyor = true);
                                    final msg = await SyncService.instance.senkronizeEt();
                                    await _yukle();
                                    widget.onDataChanged();
                                    if (!mounted) return;
                                    setState(() => _calisiyor = false);
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                                  },
                            icon: const Icon(Icons.sync),
                            label: Text(_calisiyor ? 'Eşitleniyor...' : 'Şimdi Eşitle'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withOpacity(0.35))),
                          onPressed: widget.onFirmaKoduDegisti,
                          child: const Text('Kod Değiştir'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. Akıllı Belge Tarama (Hibrit: Anahtarsız PDF + İsteğe Bağlı Gemini AI)
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Akıllı Belge Tarama (PDF & Fotoğraf)', style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _geminiKeyCtrl,
                            obscureText: true,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: glassInputDeco('Gemini API Anahtarı (İsteğe Bağlı)', hint: 'AIzaSy...'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: kGold, foregroundColor: kDeepNavy),
                          onPressed: () async {
                            await AiScannerService.instance.apiKeyKaydet(_geminiKeyCtrl.text);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('AI Tarama anahtarı kaydedildi!')));
                          },
                          child: const Text('Kaydet', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: kGold.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kGold.withOpacity(0.38)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.info_outline_rounded, color: kGold, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'API Anahtarı Zorunlu Değildir',
                                  style: TextStyle(color: kGold, fontSize: 12.5, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '• Anahtarsız (Ücretsiz & Sınırsız): Dijital e-Fatura ve banka dekontu PDF\'leri hiçbir anahtar olmadan cihazınızda otomatik okunur.\n'
                                  '• İsteğe Bağlı Gemini AI: Kamera/fotoğraf (yakıt fişi, kâğıt fatura) veya taranmış resim PDF okutmak isterseniz aistudio.google.com/apikey adresinden ücretsiz anahtar alıp buraya girebilirsiniz.',
                                  style: TextStyle(color: Colors.white.withOpacity(0.84), fontSize: 11.8, height: 1.4),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Sürüm & Otomatik Güncelleme + Bildirim Testi
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.system_update_alt_rounded, color: kCyanGlow),
                      title: const Text('Uygulama Sürümü: v${AppConfig.appVersion}', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      subtitle: Text('Yeni sürüm çıktığında otomatik uyarır', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
                      trailing: TextButton(
                        onPressed: _calisiyor ? null : _guncellemeKontrol,
                        child: const Text('Kontrol Et', style: TextStyle(color: kCyanGlow, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    if (isAndroid) ...[
                      Divider(color: Colors.white.withOpacity(0.12), height: 1),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.notifications_active_rounded, color: kEmeraldBright),
                        title: const Text('Otomatik Bildirimler Aktif', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text('Ay sonu 12:00 • 31 Aralık • Hatırlatıcılar (1 ay / 1 hafta / 1 gün / son gün)', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
                        trailing: TextButton(
                          onPressed: () => NotificationService.instance.testBildirimiGonder(),
                          child: const Text('Test Et', style: TextStyle(color: kEmeraldBright, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
