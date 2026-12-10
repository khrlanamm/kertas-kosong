import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/bimbel/kontrak.dart';
import '../tema.dart';
import '../util/bimbel/validasi.dart' show rapiTeks;
import '../util/profil.dart';

// Tampilan baca data profil, dipakai formulir pendaftaran, Data saya, dan detail pendaftar.

/// Satu baris data profil untuk ditampilkan.
typedef BarisProfil = ({String kunci, String label, String nilai});

String _tanggal(String v) {
  final t = DateTime.tryParse('${v}T00:00:00Z');
  return t == null ? v : DateFormat('d MMMM y', 'id_ID').format(t);
}

String _kuliah(Object? v) {
  final m = v is Map ? v : const {};
  final tahun = rapiTeks(m['tahunMasuk']);
  final isi = [rapiTeks(m['prodi']), rapiTeks(m['fakultas']), rapiTeks(m['kampus'])].where((e) => e.isNotEmpty).join(', ');
  return [isi, if (tahun.isNotEmpty) '(masuk $tahun)'].where((e) => e.isNotEmpty).join(' ');
}

String _minat(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) [rapiTeks(x['jurusan']), rapiTeks(x['kampus'])].where((e) => e.isNotEmpty).join(', '),
].where((e) => e.isNotEmpty).join('\n');

/// Data profil (bentuk `pengguna/{uid}`: `Pengguna.isiProfil` atau `DataPendaftar.isiProfil`) sebagai baris berlabel,
/// menurut urutan formulir Profil. Hanya kolom yang berlaku untuk domisili dan jenjangnya; yang kosong tetap ada dengan
/// `nilai` kosong.
List<BarisProfil> barisProfil(Object? profil) {
  final p = profil is Map ? profil : const {};
  String teks(String k) => rapiTeks(p[k]);
  final jenjang = teks('jenjang');
  final luar = teks('negara').isNotEmpty;
  final alamat = [teks('alamat'), teks('kota'), [teks('provinsi'), teks('kodePos')].where((e) => e.isNotEmpty).join(' ')].where((e) => e.isNotEmpty).join(', ');
  BarisProfil baris(String kunci, String label, String nilai) => (kunci: kunci, label: label, nilai: nilai);
  return [
    baris('nama', 'Nama', teks('nama')),
    baris('jenisKelamin', 'Jenis kelamin', labelJenisKelamin[teks('jenisKelamin')] ?? ''),
    baris('noHp', 'Nomor WhatsApp', teks('noHp')),
    baris('instagram', 'Instagram', teks('instagram').isEmpty ? '' : '@${teks('instagram')}'),
    baris('tanggalLahir', 'Tanggal lahir', teks('tanggalLahir').isEmpty ? '' : _tanggal(teks('tanggalLahir'))),
    if (luar) baris('negara', 'Tinggal di', [teks('kotaLuar'), teks('negara')].where((e) => e.isNotEmpty).join(', ')),
    baris('alamat', luar ? 'Alamat di Indonesia' : 'Alamat', alamat),
    baris('jenjang', 'Status', labelJenjang[jenjang] ?? ''),
    if (jenjang == Kontrak.jenjangSma) ...[
      baris('sekolah', 'Sekolah', teks('sekolah')),
      baris('kelas', 'Kelas', teks('kelas')),
      baris('minat', 'Minat jurusan dan kampus', _minat(p['minat'])),
    ],
    if (jenjang == Kontrak.jenjangGapYear) ...[
      baris('sekolah', 'Sekolah', teks('sekolah')),
      baris('tahunLulus', 'Tahun lulus', teks('tahunLulus')),
      baris('minat', 'Minat jurusan dan kampus', _minat(p['minat'])),
    ],
    if (jenjang == Kontrak.jenjangS2) baris('s2', 'Kuliah S2', _kuliah(p['s2'])),
    if (jenjang == Kontrak.jenjangS1 || jenjang == Kontrak.jenjangS2) baris('s1', 'Kuliah S1', _kuliah(p['s1'])),
  ];
}

/// Satu baris data: label kecil di atas nilainya, atau "Belum diisi".
class BarisRingkasan extends StatelessWidget {
  const BarisRingkasan({super.key, required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s2),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: tema.labelMedium?.copyWith(color: Warna.teksRedup)),
            Text(
              nilai.isEmpty ? 'Belum diisi' : nilai,
              style: tema.bodyMedium?.copyWith(color: nilai.isEmpty ? Warna.teksRedup : Warna.tinta900, fontStyle: nilai.isEmpty ? FontStyle.italic : null),
            ),
          ],
        ),
      ),
    );
  }
}
