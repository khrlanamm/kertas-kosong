import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart' show Fase;
import '../../../../tema.dart';
import '../../../../util/bimbel/validasi.dart' show normalNoHp;
import 'isian_form.dart';

/// Kartu "Data dari akun": kolom yang sudah sah saat formulir dibuka ditampilkan ringkas (bukan sebagai isian), bersama
/// email akun. Tombol "Ubah" membuka semuanya kembali menjadi isian. Kolom yang kosong atau tidak sah tetap tampil sebagai
/// isian di bagiannya ([IsianForm.ringkasKolomSah]).
class RingkasanAkun extends StatelessWidget {
  const RingkasanAkun({super.key, required this.isian, required this.email, required this.nonaktif});

  final IsianForm isian;
  final String email;
  final bool nonaktif;

  static const Map<String, String> _eligible = {'ya': 'Ya, eligible SNBP', 'tidak': 'Tidak eligible', 'belumTahu': 'Belum tahu'};

  /// Baris (label, nilai) untuk kolom yang diringkas, menurut urutan bagian formulir.
  List<(String, String)> baris() {
    final i = isian;
    String tanggal(String? v) {
      final t = v == null ? null : Fase.tanggal(v);
      return t == null ? '' : DateFormat('d MMMM y', 'id_ID').format(t);
    }

    return [
      if (i.ringkas(KolomAkun.nama)) ('Nama lengkap', i.nama.text.trim()),
      if (email.isNotEmpty) ('Email', email),
      if (i.ringkas(KolomAkun.noHp)) ('Nomor HP/WhatsApp', normalNoHp(i.noHp.text) ?? i.noHp.text.trim()),
      if (i.ringkas(KolomAkun.alamat)) ('Alamat lengkap', i.alamat.text.trim()),
      if (i.ringkas(KolomAkun.kota)) ('Kota/kabupaten', i.kota.text.trim()),
      if (i.ringkas(KolomAkun.sekolah)) ('Asal sekolah', i.sekolah.text.trim()),
      if (i.ringkas(KolomAkun.kelas)) ('Kelas', i.kelasSekolah ?? ''),
      if (i.ringkas(KolomAkun.minat))
        ('Minat jurusan dan kampus', [for (final m in i.minat) if (!m.kosong) '${m.jurusan.text.trim()}, ${m.kampus.text.trim()}'].join('\n')),
      if (i.ringkas(KolomAkun.tanggalLahir)) ('Tanggal lahir', tanggal(i.tanggalLahir)),
      if (i.ringkas(KolomAkun.snbp)) ('Eligible SNBP', _eligible[i.eligible] ?? ''),
      if (i.ringkas(KolomAkun.snbp) && i.eligible == 'ya') ('Nomor pendaftaran SNBP', i.nomorSnbp.text.trim()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('ringkasan-akun'),
      padding: const EdgeInsets.all(Jarak.s4),
      decoration: BoxDecoration(color: Warna.tinta50, border: Border.all(color: Warna.garis), borderRadius: Sudut.rSedang),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: Text('Data dari akun', style: tema.titleSmall)),
                    const SizedBox(height: 2),
                    Text('Sudah lengkap. Tekan Ubah kalau ada yang perlu diganti untuk pendaftaran ini.', style: tema.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: Jarak.s2),
              OutlinedButton(
                key: const ValueKey('tombol-ubah-ringkasan'),
                onPressed: nonaktif ? null : isian.bukaRingkasan,
                child: const Text('Ubah', semanticsLabel: 'Ubah data dari akun'),
              ),
            ],
          ),
          const SizedBox(height: Jarak.s3),
          for (final (label, nilai) in baris())
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s2),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: tema.labelMedium?.copyWith(color: Warna.teksRedup)),
                    Text(nilai, style: tema.bodyMedium?.copyWith(color: Warna.tinta900)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
