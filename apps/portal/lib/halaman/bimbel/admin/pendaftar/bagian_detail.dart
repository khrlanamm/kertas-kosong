// Isi panel detail pendaftar sebagai data murni: bagian dan baris label-isi. Foto dan catatan ada di widget lain.

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_kabar.dart' show IsianKabar;
import '../../../../data/bimbel/model_program.dart';
import '../../../../util/waktu.dart';
import '../../../../widget/ringkasan_profil.dart';

typedef BarisDetail = ({String label, String isi});
typedef BagianDetail = ({String judul, List<BarisDetail> baris});

BarisDetail _b(String label, String isi) => (label: label, isi: isi.trim().isEmpty ? '-' : isi.trim());

String _ya(bool v) => v ? 'Ya' : 'Tidak';

String _waktu(DateTime? t) => t == null ? '-' : formatTanggalJam(t);

/// Jawaban dengan label pertanyaan dari program; id yang pertanyaannya sudah dihapus tampil apa adanya. Berkas hanya
/// disebut namanya.
List<BarisDetail> _jawaban(Map<String, IsianKabar> isian, List<Pertanyaan> pertanyaan) {
  final menurutId = {for (final q in pertanyaan) q.id: q};
  return [
    for (final e in isian.entries)
      _b(
        menurutId[e.key]?.label ?? e.key,
        e.value.teks ??
            e.value.berkas?.nama ??
            [for (final id in e.value.pilihan ?? const <String>[]) menurutId[e.key]?.opsi.where((o) => o.id == id).firstOrNull?.label ?? id].join(', '),
      ),
  ];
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
      _b('Mapel yang dipilih', data.pilihanMapel.map(program.namaMapel).join(', ')),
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
