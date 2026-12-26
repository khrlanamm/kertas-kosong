import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/model_sertifikat.dart';
import '../../../data/bimbel/providers_bimbel.dart' show jamServerProvider;
import '../../../data/bimbel/providers_sertifikat.dart' show daftarSertifikatProvider;
import '../../../tema.dart';
import '../../../util/bimbel/sertifikat.dart';
import '../../../util/waktu.dart' show keWib;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/tab_bagian.dart';
import '../../../widget/umum.dart';
import 'sertifikat/daftar_sertifikat.dart';
import 'sertifikat/siapkan_sertifikat.dart';
import 'sertifikat/tambahan_sertifikat.dart';
import 'widget_program.dart';

/// Langkah "Sertifikat" (bimbel dan seminar; kontrak 4.20 sampai 4.22, 8.13, A-150): pengaturan templat nomor dan sakelar
/// **Sertifikat bisa dibuka** (lewat `kelolaProgram.simpan`, juga untuk program selesai), menyiapkan sertifikat untuk
/// penerima, sertifikat tambahan untuk orang yang tidak mendaftar (A-157), dan mengelola sertifikat yang sudah ada. Berkasnya dibuat di luar portal (Canva) lalu tautannya ditempel.
///
/// Keempat bagian itu dipisah dalam tab Pengaturan, Siapkan, Tambahan, dan Daftar (n) supaya daftar yang panjang tidak
/// menenggelamkan pengaturan. Program draf dan program yang sedang dihapus hanya punya pengaturan, tanpa tab.
class LangkahSertifikat extends ConsumerStatefulWidget {
  const LangkahSertifikat({super.key, required this.konteks});

  final KonteksLangkah konteks;

  @override
  ConsumerState<LangkahSertifikat> createState() => _LangkahSertifikatState();
}

class _LangkahSertifikatState extends ConsumerState<LangkahSertifikat> {
  ProgramBimbel get _p => widget.konteks.program;

  late final TextEditingController _templat = TextEditingController(text: _p.sertifikat?.templatNomor ?? '');
  late bool _terbuka = _p.sertifikat?.terbuka ?? false;
  bool _berubah = false;
  bool _sibuk = false;
  bool _dicoba = false;

  /// Tab yang terbuka: 0 Pengaturan, 1 Siapkan, 2 Tambahan, 3 Daftar.
  int _tab = 0;

  /// Hanya program yang sedang dihapus yang terkunci; program selesai tetap boleh mengatur sertifikat (A-150).
  bool get _bacaSaja => _p.status == StatusProgram.dihapus;

  bool get _aktif => !_bacaSaja && !_sibuk;

  /// Tahun di contoh templat nomor: tahun selesainya fase terakhir, atau tahun ini bila tanpa fase (seminar).
  int get _tahunContoh {
    final akhir = _p.fase.isEmpty ? null : Fase.tanggal(_p.fase.last.selesai);
    return (akhir ?? keWib(ref.read(jamServerProvider).sekarang())).year;
  }

  @override
  void dispose() {
    _templat.dispose();
    super.dispose();
  }

  void _tandai() {
    if (!_berubah) widget.konteks.padaBerubah(true);
    setState(() => _berubah = true);
  }

  String? get _galatTemplat => templatNomorSah(_templat.text.trim()) ? null : pesanTemplatNomor;

  Future<void> _simpan() async {
    setState(() => _dicoba = true);
    final galat = _galatTemplat;
    if (galat != null) {
      tampilkanPesan(context, galat, galat: true);
      return;
    }
    setState(() => _sibuk = true);
    final hasil = await widget.konteks.simpan({'sertifikat': PengaturanSertifikat(templatNomor: _templat.text.trim(), terbuka: _terbuka).keMap()});
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      if (hasil == null) _berubah = false;
    });
    if (hasil == null) widget.konteks.padaBerubah(false);
  }

  /// Isi tab [i]. Tab lain tetap terpasang di belakang layar (Offstage), jadi pilihan penerima, nomor yang sedang diperiksa,
  /// dan saringan tidak hilang saat admin berpindah tab.
  Widget _halaman(int i, Widget anak) => Offstage(
    offstage: _tab != i,
    child: TickerMode(enabled: _tab == i, child: anak),
  );

  @override
  Widget build(BuildContext context) {
    final contoh = templatNomorSah(_templat.text.trim()) ? isiTemplatNomor(_templat.text.trim(), 1) : null;
    final bertab = _p.status != StatusProgram.draf && !_bacaSaja;
    final jumlah = bertab ? ref.watch(daftarSertifikatProvider(_p.id)).value?.sertifikat.length : null;
    final pengaturan = KartuBagian(
      judul: 'Pengaturan sertifikat',
      ikon: Icons.tune,
      keterangan: 'Nomor sertifikat dibuat dari templat. Pemegang baru bisa membuka berkasnya setelah sakelar dinyalakan.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Simpul sendiri: tanpa ini kotak kolomnya selebar kartu untuk pembaca layar dan kontrol suara.
          Semantics(
            container: true,
            child: TextField(
              controller: _templat,
              enabled: _aktif,
              maxLength: Kontrak.batasSertifikatTemplatMaks,
              onChanged: (_) => _tandai(),
              decoration: InputDecoration(
                labelText: 'Templat nomor',
                hintText: '{n}/KK/UTBK/$_tahunContoh',
                helperText: contoh == null
                    ? 'Tulis {n} di tempat nomor urut; portal mengisinya 001, 002, dan seterusnya.'
                    : 'Nomor pertama: $contoh',
                errorText: _dicoba || (_berubah && _templat.text.trim().isNotEmpty) ? _galatTemplat : null,
                errorMaxLines: 4,
              ),
            ),
          ),
          const SizedBox(height: Jarak.s2),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sertifikat bisa dibuka'),
            subtitle: const Text(
              'Bila mati, pemegang belum bisa membuka berkas sertifikatnya. Halaman verifikasi tetap bisa dibuka siapa pun. '
              'Nyalakan setelah semua tautan berkas ditempel.',
            ),
            value: _terbuka,
            onChanged: _aktif
                ? (v) {
                    _terbuka = v;
                    _tandai();
                  }
                : null,
          ),
          const SizedBox(height: Jarak.s3),
          const Spanduk(
            nada: Nada.info,
            pesan:
                'Ingin peserta mengisi survei dulu? Buat formulir di langkah Kabar dan nyalakan "Wajib diisi sebelum sertifikat dibuka". '
                'Pemegang yang belum mengisinya diminta mengisi survei saat menekan Buka sertifikat. '
                'Terbitkan surveinya sebelum menyalakan sakelar di atas: orang yang sudah pernah membuka sertifikatnya tidak diminta '
                'mengisi survei yang terbit sesudahnya.',
          ),
        ],
      ),
    );
    return ListView(
      children: [
        Lebar(
          maks: 900,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KepalaLangkah(),
              if (bertab) ...[
                TabBagian(
                  awalanKunci: 'sertifikat',
                  terpilih: _tab,
                  padaPilih: (i) => setState(() => _tab = i),
                  tab: [
                    const ItemTabBagian(id: 'pengaturan', label: 'Pengaturan'),
                    const ItemTabBagian(id: 'siapkan', label: 'Siapkan'),
                    const ItemTabBagian(id: 'tambahan', label: 'Tambahan'),
                    ItemTabBagian(id: 'daftar', label: jumlah == null ? 'Daftar' : 'Daftar ($jumlah)'),
                  ],
                ),
                const SizedBox(height: Jarak.s4),
                _halaman(0, pengaturan),
                _halaman(1, PanelSiapkanSertifikat(program: _p, templat: () => _templat.text.trim(), padaPengaturan: () => setState(() => _tab = 0))),
                _halaman(2, PanelSertifikatTambahan(program: _p, templat: () => _templat.text.trim())),
                _halaman(3, PanelDaftarSertifikat(program: _p)),
              ] else
                pengaturan,
              const SizedBox(height: Jarak.s4),
              // Tab lain punya tombolnya sendiri: "Tersimpan" di bawahnya terbaca seolah pilihan penerima sudah tersimpan.
              BarisSimpan(berubah: _berubah, sibuk: _sibuk, bacaSaja: _bacaSaja || (_tab != 0 && !_berubah), padaSimpan: _simpan),
              if (_p.status == StatusProgram.draf) ...[
                const SizedBox(height: Jarak.s5),
                const Spanduk(nada: Nada.info, pesan: 'Sertifikat bisa disiapkan setelah program terbit.'),
              ],
              const SizedBox(height: Jarak.s10),
            ],
          ),
        ),
      ],
    );
  }
}
