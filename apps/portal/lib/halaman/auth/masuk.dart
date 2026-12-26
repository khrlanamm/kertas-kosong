import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/teks_persetujuan.dart';
import '../../data/providers.dart';
import '../../konfigurasi.dart';
import '../../layanan/auth.dart';
import '../../rute_bimbel/tujuan_daftar.dart';
import '../../tema.dart';
import '../../util/peramban.dart';
import '../../widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import '../../widget/ikon_google.dart';
import '../../widget/latar.dart';
import '../../widget/merek.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import 'langkah_daftar.dart';

/// Lebar mulai dari mana halaman masuk tampil dua kolom: panel merek di kiri dan formulir di kanan.
const double _lebarDuaKolom = 900;

class HalamanMasuk extends ConsumerStatefulWidget {
  const HalamanMasuk({super.key, this.ke, this.browserDalamAplikasi});

  /// Tujuan sesudah masuk. Bila berupa tautan pendaftaran, halaman terbuka di mode buat akun dan menunjukkan langkahnya; tautan
  /// absen seminar terbuka di mode masuk (`TujuanDaftar.masukDulu`).
  final String? ke;

  /// Paksa tampilan untuk browser bawaan aplikasi (untuk tes); null = dideteksi dari user agent.
  final bool? browserDalamAplikasi;

  @override
  ConsumerState<HalamanMasuk> createState() => _HalamanMasukState();
}

class _HalamanMasukState extends ConsumerState<HalamanMasuk> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  late final _tujuan = tujuanDaftar(widget.ke);
  late bool _daftar = ref.read(layananAuthProvider).daftarLagi || !(_tujuan?.masukDulu ?? true);
  bool _sibuk = false;
  bool _sandiTerlihat = false;

  /// Kiriman pertama di mode ini sudah ditolak: kolom diperiksa lagi setiap kali isinya berubah.
  bool _pernahDitolak = false;
  String? _galat;

  /// Kabar berhasil (tautan atur ulang kata sandi). Menetap di formulir: kalimatnya panjang dan baru berguna sesudah dibaca.
  String? _kabar;

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    super.dispose();
  }

  Future<void> _jalankan(AksiAuth jenis, Future<void> Function() aksi) async {
    // Enter di kolom tidak melewati tombol yang mati: dua kali Enter mengirim dua pendaftaran.
    if (_sibuk) return;
    setState(() {
      _sibuk = true;
      _galat = _kabar = null;
    });
    try {
      await aksi();
    } catch (e) {
      if (mounted) {
        setState(() {
          _galat = pesanGalatAuth(e, aksi: jenis);
          // Akunnya sudah ada, mis. karena tautan verifikasinya dibuka di browser lain: tinggal menekan Masuk dengan isian yang sama.
          if (jenis == AksiAuth.daftar && e is FirebaseAuthException && e.code == 'email-already-in-use') {
            _daftar = _pernahDitolak = false;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  /// Berpindah mode mulai dari awal: galat dan kabar mode sebelumnya hilang (kolomnya berganti kunci), ketikannya tetap.
  void _gantiMode() => setState(() {
    _daftar = !_daftar;
    _pernahDitolak = false;
    _galat = _kabar = null;
  });

  Future<void> _kirimEmail() async {
    if (!_form.currentState!.validate()) {
      _pernahDitolak = true;
      return;
    }
    final auth = ref.read(layananAuthProvider);
    await _jalankan(
      _daftar ? AksiAuth.daftar : AksiAuth.masuk,
      () => _daftar ? auth.daftarEmail(_email.text, _sandi.text, lanjutUrl: urlLanjut(widget.ke, Uri.base)) : auth.masukEmail(_email.text, _sandi.text),
    );
  }

  Future<void> _lupaSandi() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() {
        _galat = 'Isi email kamu dulu, lalu tekan "Lupa kata sandi" lagi.';
        _kabar = null;
      });
      return;
    }
    await _jalankan(AksiAuth.aturUlang, () async {
      await ref.read(layananAuthProvider).aturUlangSandi(email);
      // Firebase bisa menjawab berhasil juga untuk email yang belum punya akun, jadi kalimatnya bersyarat.
      if (mounted) {
        setState(
          () => _kabar = 'Kalau email ini terdaftar, tautan untuk mengatur ulang kata sandi sudah dikirim ke $email. Periksa juga folder Spam.',
        );
      }
    });
  }

  void _isianBerubah(String _) {
    if (_pernahDitolak) periksaUlangIsian(_form);
  }

  Future<void> _salinTautan() async {
    await Clipboard.setData(ClipboardData(text: Uri.base.toString()));
    if (mounted) tampilkanPesan(context, 'Tautan disalin. Tempel di Chrome atau Safari.');
  }

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.sizeOf(context).width >= _lebarDuaKolom;
    final kolomForm = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: Jarak.tepi(context), vertical: Jarak.s8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: _isi(context, lebar: lebar),
        ),
      ),
    );
    return Scaffold(
      body: lebar
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(flex: 5, child: _PanelMerek()),
                Expanded(flex: 6, child: SafeArea(child: kolomForm)),
              ],
            )
          : SafeArea(child: kolomForm),
    );
  }

  Widget _isi(BuildContext context, {required bool lebar}) {
    final tema = Theme.of(context).textTheme;
    final rata = lebar ? TextAlign.start : TextAlign.center;
    final masukDulu = _tujuan?.masukDulu ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!lebar) ...[const Center(child: MerekPortal(ukuran: 48)), const SizedBox(height: Jarak.s8)],
        // Di layar lebar nama portal sudah ada di panel kiri; kolom formulir cukup menyebut langkahnya.
        Semantics(
          header: true,
          child: Text(lebar ? (_daftar ? 'Daftar' : 'Masuk') : Konfigurasi.namaPortal, textAlign: rata, style: tema.headlineSmall),
        ),
        const SizedBox(height: Jarak.s2),
        Text(
          switch (_tujuan) {
            _ when tujuanAbsen(widget.ke) => _daftar ? 'Buat akun dulu untuk absen.' : 'Masuk untuk absen.',
            null => _daftar ? 'Buat akun untuk mengikuti seminar, bimbel, dan tryout.' : 'Masuk untuk mengikuti seminar, bimbel, dan tryout.',
            _ => _daftar ? 'Buat akun dulu untuk melanjutkan pendaftaran.' : 'Masuk untuk melanjutkan pendaftaran.',
          },
          textAlign: rata,
          style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
        ),
        const SizedBox(height: Jarak.s6),
        if (_tujuan case final tujuan? when _daftar || !masukDulu) ...[LangkahDaftar(tujuan: tujuan, langkah: 1), const SizedBox(height: Jarak.s4)],
        if (widget.browserDalamAplikasi ?? diBrowserDalamAplikasi) ...[
          Spanduk(
            nada: Nada.sorot,
            judul: 'Buka di Chrome atau Safari',
            pesan: 'Masuk dengan Google tidak berfungsi di browser bawaan aplikasi seperti Instagram atau TikTok.',
            aksi: OutlinedButton.icon(onPressed: _salinTautan, icon: const Icon(Icons.copy), label: const Text('Salin tautan')),
          ),
          const SizedBox(height: Jarak.s4),
        ],
        Card(
          child: Padding(
            padding: EdgeInsets.all(lebar ? Jarak.s6 : Jarak.s5),
            // Satu kelompok supaya browser menyimpan dan mengisi email dan kata sandi sebagai pasangan. Tanpa kunci per mode: kelompok
            // yang dilepas menawarkan menyimpan, padahal kata sandinya belum tentu dipakai.
            child: AutofillGroup(child: _formulir(context)),
          ),
        ),
        const SizedBox(height: Jarak.s4),
        _KakiMasuk(lebar: lebar),
      ],
    );
  }

  Widget _formulir(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: _sibuk ? null : () => _jalankan(AksiAuth.google, ref.read(layananAuthProvider).masukGoogle),
            icon: const IkonGoogle(),
            label: Text(_daftar ? 'Daftar dengan Google' : 'Masuk dengan Google'),
          ),
          const SizedBox(height: Jarak.s5),
          // Garis pemisah di belakang teks: teks boleh turun baris pada huruf besar tanpa meluap.
          Stack(
            alignment: Alignment.center,
            children: [
              const Divider(height: 1),
              ColoredBox(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Jarak.s3),
                  child: Text('atau dengan email', textAlign: TextAlign.center, style: tema.bodySmall),
                ),
              ),
            ],
          ),
          const SizedBox(height: Jarak.s5),
          TextFormField(
            key: ValueKey('email-$_daftar'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            // Yang pertama dipakai browser: pengelola kata sandi mencari `username`.
            autofillHints: const [AutofillHints.username, AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email'),
            onChanged: _isianBerubah,
            validator: (v) => (v == null || !v.contains('@')) ? 'Masukkan email yang valid.' : null,
          ),
          const SizedBox(height: Jarak.s3),
          TextFormField(
            key: ValueKey('sandi-$_daftar'),
            controller: _sandi,
            obscureText: !_sandiTerlihat,
            autofillHints: [_daftar ? AutofillHints.newPassword : AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Kata sandi',
              suffixIcon: IconButton(
                tooltip: _sandiTerlihat ? 'Sembunyikan' : 'Tampilkan',
                icon: Icon(_sandiTerlihat ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _sandiTerlihat = !_sandiTerlihat),
              ),
            ),
            validator: (v) =>
                (v == null || v.length < (_daftar ? 8 : 1)) ? (_daftar ? 'Kata sandi minimal 8 karakter.' : 'Masukkan kata sandi.') : null,
            onChanged: _isianBerubah,
            onFieldSubmitted: (_) => _kirimEmail(),
          ),
          if (_galat != null) ...[const SizedBox(height: Jarak.s3), Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galat)],
          if (_kabar != null) ...[const SizedBox(height: Jarak.s3), Spanduk(umumkan: true, pesan: _kabar)],
          const SizedBox(height: Jarak.s4),
          FilledButton(
            onPressed: _sibuk ? null : _kirimEmail,
            child: _sibuk
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_daftar ? 'Daftar' : 'Masuk'),
          ),
          const SizedBox(height: Jarak.s2),
          // Berdampingan bila muat; bertumpuk di tengah pada layar sempit atau huruf besar.
          OverflowBar(
            alignment: _daftar ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.center,
            children: [
              TextButton(
                onPressed: _sibuk ? null : _gantiMode,
                child: Text(_daftar ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar', textAlign: TextAlign.center),
              ),
              if (!_daftar)
                TextButton(
                  onPressed: _sibuk ? null : _lupaSandi,
                  child: const Text('Lupa kata sandi', textAlign: TextAlign.center),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Di bawah formulir: siapa yang mengelola portal, lalu tautan ke kebijakan privasi, kontak, dan website. Bantuan menuju
/// halaman kontak website supaya nomor dan alamatnya hanya diubah di satu tempat.
class _KakiMasuk extends ConsumerWidget {
  const _KakiMasuk({required this.lebar});

  final bool lebar;

  Future<void> _buka(BuildContext context, WidgetRef ref, String url) async {
    var terbuka = false;
    try {
      terbuka = await ref.read(pembukaTautanProvider)(url);
    } catch (_) {
      // Ditangani di bawah, sama seperti tautan yang ditolak browser.
    }
    if (!terbuka && context.mounted) tampilkanPesan(context, 'Tautan tidak bisa dibuka. Coba lagi.', galat: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tautan = {
      'Kebijakan Privasi': TeksPersetujuan.urlPrivasi,
      'Bantuan': '${Konfigurasi.urlWebsite}/kontak',
      Uri.parse(Konfigurasi.urlWebsite).host: Konfigurasi.urlWebsite,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Gratis. Dikelola Komunitas Kertas Kosong.',
          textAlign: lebar ? TextAlign.start : TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup),
        ),
        const SizedBox(height: Jarak.s1),
        // Di layar lebar tautan sejajar dengan teks di atasnya; di HP jaraknya cukup rapat untuk satu baris.
        Wrap(
          alignment: lebar ? WrapAlignment.start : WrapAlignment.center,
          spacing: lebar ? Jarak.s5 : 0,
          children: [
            for (final MapEntry(key: label, value: url) in tautan.entries)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: lebar ? 0 : Jarak.s2)),
                onPressed: () => _buka(context, ref, url),
                child: Text(label),
              ),
          ],
        ),
      ],
    );
  }
}

/// Panel merek di kiri halaman masuk pada layar lebar: latar tinta tua bergaris buku, tanda kertas, dan nama portal.
class _PanelMerek extends StatelessWidget {
  const _PanelMerek();

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return ColoredBox(
      color: Warna.tinta900,
      child: LatarGarisBuku(
        warna: Colors.white.withValues(alpha: 0.06),
        child: SafeArea(
          // Panel hanya hiasan dan ringkasan: pada jendela yang sangat pendek isinya dipotong, bukan meluap.
          child: ClipRect(
            child: OverflowBox(
              minHeight: 0,
              maxHeight: double.infinity,
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Jarak.s10 + Jarak.s8, vertical: Jarak.s10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const MerekPortal(ukuran: 64, terang: true),
                    const SizedBox(height: Jarak.s10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Konfigurasi.namaPortal, style: tema.headlineLarge?.copyWith(color: Colors.white, height: 1.15)),
                          const SizedBox(height: Jarak.s4),
                          Text(
                            'Satu akun untuk seminar, kelas bimbel, dan tryout.',
                            style: tema.bodyLarge?.copyWith(color: Warna.tinta100, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
