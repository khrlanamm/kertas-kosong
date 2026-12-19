// Isi panel detail pendaftar sebagai data murni: bagian dan baris label-isi. Foto dan catatan ada di widget lain.

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_kabar.dart' show IsianKabar;
import '../../../../data/bimbel/model_program.dart';
import '../../../../util/bimbel/penempatan.dart' show teksPilihanMapel;
import '../../../../util/waktu.dart';
import '../../../../widget/ringkasan_profil.dart';
import 'saring.dart' show teksJawaban;

/// [berkas] = id pertanyaan bila jawabannya berkas yang bisa dibuka.
typedef BarisDetail = ({String label, String isi, String? berkas});
typedef BagianDetail = ({String judul, List<BarisDetail> baris});

BarisDetail _b(String label, String isi, {String? berkas}) => (label: label, isi: isi.trim().isEmpty ? '-' : isi.trim(), berkas: berkas);

String _ya(bool v) => v ? 'Ya' : 'Tidak';

String _waktu(DateTime? t) => t == null ? '-' : formatTanggalJam(t);

/// Jawaban menurut urutan pertanyaan di program; jawaban yang pertanyaannya sudah dihapus menyusul dengan id-nya.
List<BarisDetail> _jawaban(Map<String, IsianKabar> isian, List<Pertanyaan> pertanyaan) {
  final menurutId = {for (final q in pertanyaan) q.id: q};
  final urut = [for (final q in pertanyaan) if (isian.containsKey(q.id)) q.id, for (final id in isian.keys) if (!menurutId.containsKey(id)) id];
  return [
    for (final id in urut)
      _b(menurutId[id]?.label ?? id, teksJawaban(isian[id]!, menurutId[id]), berkas: isian[id]!.berkas == null ? null : id),
  ];
}

/// Perbandingan profil TERBARU akun ([terbaru], bentuk `pengguna/{uid}`) dengan salinan saat mendaftar (A-181): hanya kolom yang
/// berubah, berlabel "... (diubah)" dan berisi nilai terbaru. Tidak ada perubahan: satu baris "Sama dengan profil saat
/// mendaftar.". [terbaru] null (akun sudah dihapus): null.
BagianDetail? bagianProfilTerbaru(PendaftarProgram d, Map<String, Object?>? terbaru, {String emailTerbaru = ''}) {
  if (terbaru == null) return null;
  final lama = {for (final b in barisProfil(d.data.isiProfil)) b.kunci: b.nilai};
  final baris = <BarisDetail>[
    if (emailTerbaru.isNotEmpty && emailTerbaru != d.email) _b('Email (diubah)', emailTerbaru),
    for (final b in barisProfil(terbaru))
      if ((lama[b.kunci] ?? '') != b.nilai) _b('${b.label} (diubah)', b.nilai),
  ];
  return (judul: 'Profil terbaru', baris: baris.isEmpty ? [_b('Perubahan', 'Sama dengan profil saat mendaftar.')] : baris);
}

/// Semua data [d] untuk panel detail admin. Bagian tanpa baris tidak dimasukkan.
List<BagianDetail> bagianDetail(PendaftarProgram d, ProgramBimbel program) {
  final data = d.data;
  final s = data.setuju;
  final bagian = <BagianDetail>[];
  void tambah(String judul, List<BarisDetail> baris) {
    if (baris.isNotEmpty) bagian.add((judul: judul, baris: baris));
  }

  tambah('Profil saat mendaftar', [_b('Email', d.email), for (final b in barisProfil(data.isiProfil)) _b(b.label, b.nilai)]);
  if (d.peran.staf) {
    tambah('Pilihan mapel', [
      _b('Mapel yang dipilih', teksPilihanMapel(data.pilihanMapel, program.namaMapel)),
      _b('Pengalaman mengajar', data.pengalaman),
      _b('Sanggup mengikuti program', _ya(data.kesanggupan)),
    ]);
  }
  tambah('Jawaban pertanyaan', _jawaban(data.isian, program.aturan(d.peran).pertanyaan));
  tambah('Persetujuan', [
    _b('Data pribadi', _ya(s.data)),
    if (s.rekaman != null) _b('Rekaman kelas', _ya(s.rekaman!)),
    if (s.kontrak != null) _b('Kontrak belajar', _ya(s.kontrak!)),
    if (s.tampilTim != null) _b('Tampil di tim pengajar', _ya(s.tampilTim!)),
    if (s.izinOrangTua) _b('Izin orang tua atau wali', 'Ya'),
    _b('Versi kebijakan', s.versi),
    _b('Disetujui pada', _waktu(s.pada)),
  ]);
  tambah('Pendaftaran', [_b('Mendaftar', _waktu(d.dibuat)), if (d.diputuskanPada != null) _b('Diputuskan', _waktu(d.diputuskanPada))]);
  return bagian;
}
