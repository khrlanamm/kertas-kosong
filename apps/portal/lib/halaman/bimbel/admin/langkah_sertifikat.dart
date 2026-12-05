import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/model_sertifikat.dart';
import '../../../tema.dart';
import '../../../util/bimbel/sertifikat.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'sertifikat/daftar_sertifikat.dart';
import 'sertifikat/siapkan_sertifikat.dart';
import 'sertifikat/tambahan_sertifikat.dart';
import 'widget_program.dart';

/// Langkah "Sertifikat" (bimbel dan seminar; kontrak 4.20 sampai 4.22, 8.13, A-150): pengaturan templat nomor dan sakelar
/// **Sertifikat bisa dibuka** (lewat `kelolaProgram.simpan`, juga untuk program selesai), menyiapkan sertifikat untuk
/// penerima, sertifikat tambahan untuk orang yang tidak mendaftar (A-157), dan mengelola sertifikat yang sudah ada. Berkasnya dibuat di luar portal (Canva) lalu tautannya ditempel.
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

  /// Hanya program yang sedang dihapus yang terkunci; program selesai tetap boleh mengatur sertifikat (A-150).
  bool get _bacaSaja => _p.status == StatusProgram.dihapus;

  bool get _aktif => !_bacaSaja && !_sibuk;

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

  @override
  Widget build(BuildContext context) {
    final contoh = templatNomorSah(_templat.text.trim()) ? isiTemplatNomor(_templat.text.trim(), 1) : null;
    return ListView(
      children: [
        Lebar(
          maks: 900,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KepalaLangkah(),
              KartuBagian(
                judul: 'Pengaturan sertifikat',
                ikon: Icons.tune,
                keterangan: 'Nomor sertifikat dibuat dari templat. Pemegang baru bisa membuka berkasnya setelah sakelar dinyalakan.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _templat,
                      enabled: _aktif,
                      maxLength: Kontrak.batasSertifikatTemplatMaks,
                      onChanged: (_) => _tandai(),
                      decoration: InputDecoration(
                        labelText: 'Templat nomor',
                        hintText: '{n}/KK/UTBK/2027',
                        helperText: contoh == null
                            ? 'Tulis {n} di tempat nomor urut; portal mengisinya 001, 002, dan seterusnya.'
                            : 'Nomor pertama: $contoh',
                        helperMaxLines: 2,
                        errorText: _dicoba || (_berubah && _templat.text.trim().isNotEmpty) ? _galatTemplat : null,
                        errorMaxLines: 4,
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
                          'Pemegang yang belum mengisinya diminta mengisi survei saat menekan Buka sertifikat.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Jarak.s4),
              BarisSimpan(berubah: _berubah, sibuk: _sibuk, bacaSaja: _bacaSaja, padaSimpan: _simpan),
              const SizedBox(height: Jarak.s5),
              if (_p.status == StatusProgram.draf)
                const Spanduk(nada: Nada.info, pesan: 'Sertifikat bisa disiapkan setelah program terbit.')
              else if (!_bacaSaja) ...[
                PanelSiapkanSertifikat(program: _p, templat: () => _templat.text.trim()),
                const SizedBox(height: Jarak.s5),
                PanelSertifikatTambahan(program: _p, templat: () => _templat.text.trim()),
                const SizedBox(height: Jarak.s5),
                PanelDaftarSertifikat(program: _p),
              ],
              const SizedBox(height: Jarak.s10),
            ],
          ),
        ),
      ],
    );
  }
}
