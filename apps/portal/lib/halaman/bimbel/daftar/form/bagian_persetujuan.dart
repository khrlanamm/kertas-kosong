import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/teks_persetujuan.dart';
import '../../../../tema.dart';
import '../../../../widget/spanduk.dart';
import 'isian_form.dart';
import 'kolom.dart';

/// Bagian persetujuan: kotak centang terpisah untuk tiap hal, dengan teks dari [TeksPersetujuan] (siapa melihat apa),
/// tautan kebijakan privasi, dan versi kebijakan yang dikirim sebagai `setuju.versi`.
class BagianPersetujuan extends StatelessWidget {
  const BagianPersetujuan({super.key, required this.isian, required this.tampilNama, required this.nonaktif});

  final IsianForm isian;

  /// `program.tampilNama`: menentukan penjelasan nama tampil peserta.
  final TampilNama tampilNama;
  final bool nonaktif;

  Future<void> _bukaKebijakan() async {
    try {
      await launchUrl(Uri.parse(TeksPersetujuan.urlPrivasi), mode: LaunchMode.externalApplication);
    } catch (_) {
      // Tautan tetap tertulis di layar; gagal membuka tidak menghalangi pendaftaran.
    }
  }

  @override
  Widget build(BuildContext context) {
    final peserta = isian.peserta;
    final seminar = isian.seminar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JudulBagian(TeksPersetujuan.judulBagian),
        Text(TeksPersetujuan.pengantar),
        const SizedBox(height: Jarak.s1),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('tautan-privasi'),
            onPressed: _bukaKebijakan,
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text(TeksPersetujuan.tautanPrivasi),
          ),
        ),
        Text('${TeksPersetujuan.urlPrivasiTampil} (${TeksPersetujuan.catatanVersi})', style: Theme.of(context).textTheme.bodySmall),
        if (peserta) ...[
          const SizedBox(height: Jarak.s4),
          Spanduk(
            ikon: Icons.badge_outlined,
            isi: Text(TeksPersetujuan.namaTampilPeserta(tampilNama, isian.nama), key: const ValueKey('info-nama-tampil')),
          ),
        ],
        const SizedBox(height: Jarak.s4),
        _KotakCentang(
          children: [
            KotakSetuju(
              key: const ValueKey('setuju-data'),
              jangkar: isian.jangkar('setuju-data'),
              judul: seminar ? TeksPersetujuan.seminarDataJudul : (peserta ? TeksPersetujuan.pesertaDataJudul : TeksPersetujuan.stafDataJudul),
              teks: seminar ? TeksPersetujuan.seminarData : (peserta ? TeksPersetujuan.pesertaData : TeksPersetujuan.stafData),
              nilai: isian.setujuData,
              padaUbah: (v) => isian.ubah(() => isian.setujuData = v),
              aktif: !nonaktif,
            ),
            if (!seminar)
              KotakSetuju(
                key: const ValueKey('setuju-rekaman'),
                jangkar: isian.jangkar('setuju-rekaman'),
                judul: peserta ? TeksPersetujuan.pesertaRekamanJudul : TeksPersetujuan.stafRekamanJudul,
                teks: peserta ? TeksPersetujuan.pesertaRekaman : TeksPersetujuan.stafRekaman,
                nilai: isian.setujuRekaman,
                padaUbah: (v) => isian.ubah(() => isian.setujuRekaman = v),
                aktif: !nonaktif,
              ),
            if (peserta)
              KotakSetuju(
                key: const ValueKey('setuju-kontrak'),
                jangkar: isian.jangkar('setuju-kontrak'),
                judul: TeksPersetujuan.pesertaKontrakJudul,
                teks: TeksPersetujuan.pesertaKontrak,
                nilai: isian.setujuKontrak,
                padaUbah: (v) => isian.ubah(() => isian.setujuKontrak = v),
                aktif: !nonaktif,
              ),
            if (isian.staf) ...[
              KotakSetuju(
                key: const ValueKey('setuju-tampil-tim'),
                judul: TeksPersetujuan.stafTampilTimJudul,
                teks: TeksPersetujuan.stafTampilTim,
                nilai: isian.setujuTampilTim,
                wajib: false,
                sekarang: isian.tampilTimTersimpan == true ? TeksPersetujuan.stafTampilTimSekarang : null,
                padaUbah: (v) => isian.ubah(() => isian.setujuTampilTim = v),
                aktif: !nonaktif,
              ),
              KotakSetuju(
                key: const ValueKey('setuju-kesanggupan'),
                jangkar: isian.jangkar('setuju-kesanggupan'),
                judul: TeksPersetujuan.stafKesanggupanJudul,
                teks: TeksPersetujuan.stafKesanggupan,
                nilai: isian.kesanggupan,
                pesanGalat: pesanKesanggupan,
                padaUbah: (v) => isian.ubah(() => isian.kesanggupan = v),
                aktif: !nonaktif,
              ),
            ],
            if (isian.anak)
              KotakSetuju(
                key: const ValueKey('setuju-izin-orang-tua'),
                jangkar: isian.jangkar('setuju-izin-orang-tua'),
                judul: TeksPersetujuan.izinOrangTuaJudul,
                teks: TeksPersetujuan.izinOrangTua,
                nilai: isian.izinOrangTua,
                pesanGalat: pesanIzinOrangTua,
                padaUbah: (v) => isian.ubah(() => isian.izinOrangTua = v),
                aktif: !nonaktif,
              ),
          ],
        ),
      ],
    );
  }
}

/// Kotak bertinta muda berisi kotak-kotak centang persetujuan, supaya terbaca sebagai langkah terakhir sebelum mengirim.
/// Memakai [Material] (bukan kotak berwarna biasa) supaya percikan ketukan baris centang tetap terlihat.
class _KotakCentang extends StatelessWidget {
  const _KotakCentang({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Warna.tinta50,
    shape: const RoundedRectangleBorder(
      borderRadius: Sudut.rSedang,
      side: BorderSide(color: Warna.tinta100),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(Jarak.s2, Jarak.s1, Jarak.s3, Jarak.s1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, anak) in children.indexed) ...[if (i > 0) const Divider(height: 1), anak],
        ],
      ),
    ),
  );
}
