import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'models/models.dart';
import 'screens/ayarlar_screen.dart';
import 'screens/firma_kodu_screen.dart';
import 'screens/giris_screen.dart';
import 'screens/kayitlar_screen.dart';
import 'screens/raporlar_screen.dart';
import 'services/db_service.dart';
import 'services/notification_service.dart';
import 'services/sync_service.dart';
import 'services/update_service.dart';
import 'widgets/glass_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initializeDateFormatting('tr_TR', null);
  } catch (_) {}

  // Web/QR bağlantısı (?kod=FATIRA-XXXX) ile açıldıysa kodu otomatik kaydet
  if (kIsWeb) {
    final kodParam = Uri.base.queryParameters['kod'];
    if (kodParam != null && kodParam.trim().length >= 4) {
      await DbService.instance.firmaKoduKaydet(kodParam);
    }
  }

  runApp(const FatiraApp());

  Future.microtask(() async {
    try {
      await DbService.instance.init();
    } catch (_) {}
    try {
      await NotificationService.instance.init();
    } catch (_) {}
  });
}

class FatiraApp extends StatelessWidget {
  const FatiraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FATIRA',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kEmerald,
          brightness: Brightness.dark,
          primary: kEmerald,
          secondary: kGold,
        ),
        scaffoldBackgroundColor: kDeepNavy,
      ),
      home: const BaslangicYonlendirici(),
    );
  }
}

class BaslangicYonlendirici extends StatefulWidget {
  const BaslangicYonlendirici({super.key});

  @override
  State<BaslangicYonlendirici> createState() => _BaslangicYonlendiriciState();
}

class _BaslangicYonlendiriciState extends State<BaslangicYonlendirici> {
  String? _firmaKodu;
  bool _yuklendi = false;

  @override
  void initState() {
    super.initState();
    _kontrol();
  }

  Future<void> _kontrol() async {
    await DbService.instance.init();
    final fk = await DbService.instance.firmaKoduGetir();
    if (!mounted) return;
    setState(() {
      _firmaKodu = fk;
      _yuklendi = true;
    });
    if (fk != null && fk.isNotEmpty) {
      SyncService.instance.senkronizeEt();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget hedef;
    if (!_yuklendi) {
      hedef = const Scaffold(
        key: ValueKey('loading'),
        body: LiquidGlassBackground(child: Center(child: CircularProgressIndicator(color: kGold))),
      );
    } else if (_firmaKodu == null || _firmaKodu!.isEmpty) {
      hedef = FirmaKoduScreen(key: const ValueKey('kod'), onTamamlandi: _kontrol);
    } else {
      hedef = AnaKabuk(
        key: ValueKey('ana_${_firmaKodu!}'),
        firmaKodu: _firmaKodu!,
        onFirmaKoduDegistir: () => setState(() => _firmaKodu = null),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
      child: hedef,
    );
  }
}

class AnaKabuk extends StatefulWidget {
  final String firmaKodu;
  final VoidCallback onFirmaKoduDegistir;
  const AnaKabuk({super.key, required this.firmaKodu, required this.onFirmaKoduDegistir});

  @override
  State<AnaKabuk> createState() => _AnaKabukState();
}

class _AnaKabukState extends State<AnaKabuk> with WidgetsBindingObserver {
  int _secili = 0;
  int _refreshTrigger = 0;
  GuncellemeBilgisi? _yeniSurum;
  bool _syncCalisiyor = false;
  List<Hatirlatici> _hatirlaticilar = [];
  List<Plaka> _plakalar = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hatirlaticilariYukle();
    _guncellemeBak();
    _sessizSenkronize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _sessizSenkronize();
    }
  }

  Future<void> _hatirlaticilariYukle() async {
    try {
      final ht = await DbService.instance.hatirlaticilariGetir();
      final pl = await DbService.instance.plakalariGetir();
      ht.sort((a, b) => a.kalanGun.compareTo(b.kalanGun));
      if (!mounted) return;
      setState(() {
        _hatirlaticilar = ht;
        _plakalar = pl;
      });
    } catch (_) {}
  }

  Future<void> _sessizSenkronize() async {
    if (_syncCalisiyor) return;
    _syncCalisiyor = true;
    try {
      final msg = await SyncService.instance.senkronizeEt();
      await _hatirlaticilariYukle();
      await NotificationService.instance.tumBildirimleriPlanla();
      if (mounted && msg.startsWith('Bulut senkronizasyonu')) {
        setState(() => _refreshTrigger++);
      }
    } finally {
      _syncCalisiyor = false;
    }
  }

  Future<void> _guncellemeBak() async {
    if (kIsWeb) return;
    final info = await UpdateService.instance.kontrolEt();
    if (mounted && info != null) {
      setState(() => _yeniSurum = info);
    }
  }

  void _veriDegisti() {
    setState(() => _refreshTrigger++);
    _hatirlaticilariYukle();
  }

  String _kisaEtiket(Hatirlatici h) {
    final ad = h.baslik.trim().isNotEmpty ? h.baslik.trim() : h.tur;
    final kisaltilmis = ad.length > 11 ? '${ad.substring(0, 10)}…' : ad;
    final kg = h.kalanGun;
    if (kg < 0) return '$kisaltilmis • Geçti!';
    if (kg == 0) return '$kisaltilmis • BUGÜN!';
    if (kg == 1) return '$kisaltilmis • Yarın';
    return '$kisaltilmis • ${kg}g';
  }

  String _kalanMetin(int kg) {
    if (kg < 0) return '${kg.abs()} gün geçti';
    if (kg == 0) return 'BUGÜN SON GÜN';
    if (kg == 1) return 'Yarın son gün';
    if (kg == 7) return '1 hafta kaldı';
    if (kg == 30) return '1 ay kaldı';
    return '$kg gün kaldı';
  }

  Color _kalanRenk(int kg) {
    if (kg <= 3) return Colors.redAccent;
    if (kg <= 30) return kGold;
    return kEmeraldBright;
  }

  Future<void> _hatirlaticiEkleDiyalogu({VoidCallback? onEklendi}) async {
    await _hatirlaticilariYukle();
    if (!mounted) return;
    String tur = hatirlaticiTurleri.first;
    String? plakaId = _plakalar.isNotEmpty ? _plakalar.first.id : null;
    DateTime bitis = DateTime.now().add(const Duration(days: 30));
    final baslikCtrl = TextEditingController();
    final notCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF0F2140),
          title: const Text('Yeni Hatırlatıcı Ekle', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: tur,
                  dropdownColor: const Color(0xFF0F2140),
                  style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Hatırlatıcı Türü'),
                  items: hatirlaticiTurleri
                      .map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(color: Colors.white))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => tur = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: plakaId,
                  dropdownColor: const Color(0xFF0F2140),
                  style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Araç / Plaka (Opsiyonel)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Genel', style: TextStyle(color: Colors.white70))),
                    ..._plakalar.map((p) => DropdownMenuItem<String?>(value: p.id, child: Text(p.plaka, style: const TextStyle(color: Colors.white)))),
                  ],
                  onChanged: (v) => setDlg(() => plakaId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: baslikCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Başlık', hint: 'Örn: Kasko Yenileme'),
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: bitis,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2035),
                      locale: const Locale('tr', 'TR'),
                    );
                    if (picked != null) setDlg(() => bitis = picked);
                  },
                  child: InputDecorator(
                    decoration: glassInputDeco('Bitiş Tarihi', suffixIcon: const Icon(Icons.calendar_month, color: kGold)),
                    child: Text(tarihTr(tarihIso(bitis)), style: const TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Notlar (Opsiyonel)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal', style: TextStyle(color: Colors.white70))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kEmerald),
              onPressed: () async {
                final b = baslikCtrl.text.trim().isEmpty ? tur : baslikCtrl.text.trim();
                await DbService.instance.hatirlaticiEkle(
                  plakaId: plakaId,
                  baslik: b,
                  tur: tur,
                  bitisTarihi: tarihIso(bitis),
                  notlar: notCtrl.text,
                );
                await NotificationService.instance.tumBildirimleriPlanla();
                SyncService.instance.senkronizeEt();
                if (ctx.mounted) Navigator.pop(ctx);
                await _hatirlaticilariYukle();
                _veriDegisti();
                onEklendi?.call();
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _hatirlaticiSilOnayli(Hatirlatici h, VoidCallback onSilindi) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F2140),
        title: const Text('Hatırlatıcıyı Sil', style: TextStyle(color: Colors.white)),
        content: Text(
          '${h.plakaAd != null ? "${h.plakaAd} • " : ""}${h.baslik} (${tarihTr(h.bitisTarihi)}) hatırlatıcısını silmek istiyor musunuz?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal', style: TextStyle(color: Colors.white70))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Evet, Sil'),
          ),
        ],
      ),
    );
    if (onay == true) {
      await DbService.instance.hatirlaticiSil(h.id);
      await NotificationService.instance.tumBildirimleriPlanla();
      SyncService.instance.senkronizeEt();
      await _hatirlaticilariYukle();
      _veriDegisti();
      onSilindi();
    }
  }

  void _hatirlaticiMenusuAc() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F2140),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.78),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.notifications_active_rounded, color: kGold, size: 24),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Hatırlatıcılar & Sayaç',
                          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: kCyanGlow, foregroundColor: kDeepNavy),
                        onPressed: () => _hatirlaticiEkleDiyalogu(onEklendi: () {
                          if (ctx.mounted) setSheet(() {});
                        }),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Ekle', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bitiş tarihinden 1 ay, 1 hafta, 1 gün önce ve son gün otomatik bildirim gönderilir.',
                    style: TextStyle(color: Colors.white.withOpacity(0.68), fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  if (_hatirlaticilar.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          Icon(Icons.event_available_rounded, color: Colors.white.withOpacity(0.3), size: 42),
                          const SizedBox(height: 8),
                          Text(
                            'Henüz hatırlatıcı eklenmedi.\nSigorta, kasko veya muayene eklemek için "Ekle" butonuna dokunun.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white.withOpacity(0.62), fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _hatirlaticilar.length,
                        separatorBuilder: (_, __) => Divider(color: Colors.white.withOpacity(0.1), height: 1),
                        itemBuilder: (_, i) {
                          final h = _hatirlaticilar[i];
                          final kg = h.kalanGun;
                          final clr = _kalanRenk(kg);
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            leading: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: clr.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: clr.withOpacity(0.5)),
                              ),
                              child: Text(
                                kg <= 0 ? '!' : '${kg}g',
                                style: TextStyle(color: clr, fontWeight: FontWeight.w900, fontSize: 12.5),
                              ),
                            ),
                            title: Text(
                              '${h.plakaAd != null ? "${h.plakaAd} • " : ""}${h.baslik}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${h.tur} • ${tarihTr(h.bitisTarihi)} • ${_kalanMetin(kg)}',
                                  style: TextStyle(color: clr, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                if (h.notlar.trim().isNotEmpty)
                                  Text(
                                    h.notlar.trim(),
                                    style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11.5),
                                  ),
                              ],
                            ),
                            trailing: IconButton(
                              tooltip: 'Sil',
                              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                              onPressed: () => _hatirlaticiSilOnayli(h, () {
                                if (ctx.mounted) setSheet(() {});
                              }),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ustHatirlaticiButonu() {
    final enYakin = _hatirlaticilar.isNotEmpty ? _hatirlaticilar.first : null;
    final renk = enYakin == null ? kCyanGlow : _kalanRenk(enYakin.kalanGun);
    final metin = enYakin == null ? 'Hatırlatıcı' : _kisaEtiket(enYakin);
    final adet = _hatirlaticilar.length;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: _hatirlaticiMenusuAc,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: renk.withOpacity(0.16),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: renk.withOpacity(0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              enYakin == null ? Icons.notifications_none_rounded : Icons.notifications_active_rounded,
              color: renk,
              size: 16,
            ),
            const SizedBox(width: 5),
            Text(
              metin,
              style: TextStyle(color: renk, fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
            if (adet > 1) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: renk.withOpacity(0.28),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '+${adet - 1}',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ekranlar = [
      GirisScreen(refreshTrigger: _refreshTrigger, onDataChanged: _veriDegisti),
      KayitlarScreen(refreshTrigger: _refreshTrigger, onDataChanged: _veriDegisti),
      RaporlarScreen(refreshTrigger: _refreshTrigger),
      AyarlarScreen(onDataChanged: _veriDegisti, onFirmaKoduDegisti: widget.onFirmaKoduDegistir),
    ];

    final genisEkran = MediaQuery.of(context).size.width >= 860;

    return Scaffold(
      extendBody: true,
      body: LiquidGlassBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Üst Çubuk (Proje kodu gizli — ekran görüntüsü güvenliği; yerine Hatırlatıcı & Sayaç menüsü)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: GlassCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  borderRadius: 18,
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset('assets/icon/fatira_icon.png', width: genisEkran ? 36 : 32, height: genisEkran ? 36 : 32, fit: BoxFit.cover),
                      ),
                      if (!genisEkran) ...[
                        const SizedBox(width: 10),
                        const FatiraLogoText(fontSize: 19),
                      ],
                      const Spacer(),
                      _ustHatirlaticiButonu(),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Bulutla Eşitle',
                        icon: const Icon(Icons.sync_rounded, color: Colors.white),
                        onPressed: () async {
                          final msg = await SyncService.instance.senkronizeEt();
                          _veriDegisti();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Otomatik Güncelleme Bildirim Bandı
              if (_yeniSurum != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: GlassCard(
                    tint: kGold,
                    borderColor: kGold,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    borderRadius: 14,
                    child: Row(
                      children: [
                        const Icon(Icons.system_update_alt, color: kGold, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('Yeni FATIRA sürümü hazır (v${_yeniSurum!.yeniSurum})!',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                        TextButton(
                          onPressed: () => UpdateService.instance.guncellemeSayfasiniAc(_yeniSurum!.indirmeUrl),
                          child: const Text('İndir', style: TextStyle(color: kGold, fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                  ),
                ),

              Expanded(
                child: genisEkran
                    ? Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 4, 16),
                            child: GlassCard(
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                              borderRadius: 22,
                              child: NavigationRail(
                                backgroundColor: Colors.transparent,
                                selectedIndex: _secili,
                                onDestinationSelected: (i) => setState(() => _secili = i),
                                labelType: NavigationRailLabelType.all,
                                indicatorColor: kGold.withOpacity(0.24),
                                destinations: const [
                                  NavigationRailDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard, color: kGold), label: Text('Panel')),
                                  NavigationRailDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt, color: kGold), label: Text('Kayıtlar')),
                                  NavigationRailDestination(icon: Icon(Icons.assessment_outlined), selectedIcon: Icon(Icons.assessment, color: kGold), label: Text('Raporlar')),
                                  NavigationRailDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings, color: kGold), label: Text('Ayarlar')),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 190),
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: SlideTransition(
                                  position: Tween<Offset>(begin: const Offset(0.02, 0), end: Offset.zero).animate(anim),
                                  child: child,
                                ),
                              ),
                              child: KeyedSubtree(key: ValueKey('pc_$_secili'), child: ekranlar[_secili]),
                            ),
                          ),
                        ],
                      )
                    : AnimatedSwitcher(
                        duration: const Duration(milliseconds: 190),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(anim),
                            child: child,
                          ),
                        ),
                        child: KeyedSubtree(key: ValueKey('mob_$_secili'), child: ekranlar[_secili]),
                      ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: genisEkran
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Container(
                      height: 62,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A1931).withOpacity(0.82),
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: Colors.white.withOpacity(0.22), width: 1.0),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _navItem(0, Icons.dashboard_outlined, Icons.dashboard, 'Panel'),
                          _navItem(1, Icons.list_alt_outlined, Icons.list_alt, 'Kayıtlar'),
                          _navItem(2, Icons.assessment_outlined, Icons.assessment, 'Raporlar'),
                          _navItem(3, Icons.settings_outlined, Icons.settings, 'Ayarlar'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _navItem(int idx, IconData icon, IconData activeIcon, String label) {
    final secili = _secili == idx;
    return GestureDetector(
      onTap: () => setState(() => _secili = idx),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: secili ? kGold.withOpacity(0.22) : Colors.transparent, borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(secili ? activeIcon : icon, color: secili ? kGold : Colors.white60, size: 22),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: secili ? Colors.white : Colors.white60, fontSize: 10.5, fontWeight: secili ? FontWeight.w800 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}
