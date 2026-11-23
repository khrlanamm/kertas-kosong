// Isi panel detail pendaftar sebagai data murni: bagian dan baris label-isi menurut peran. Foto dan catatan ada di widget lain.

import 'package:intl/intl.dart';

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../util/waktu.dart';

typedef BarisDetail = ({String label, String isi});
typedef BagianDetail = ({String judul, List<BarisDetail> baris});

const _labelSnbp = {'ya': 'Eligible', 'tidak': 'Tidak eligible', 'belumTahu': 'Belum tahu'};

BarisDetail _b(String label, String isi) => (label: label, isi: isi.trim().isEmpty ? '-' : isi.trim());

String _ya(bool v) => v ? 'Ya' : 'Tidak';

String _tanggalLahir(String teks) {
  if (Fase.tanggal(teks) == null) return teks;
  return DateFormat('d MMMM y', 'id_ID').format(DateTime.parse(teks));
}

String _waktu(DateTime? t) => t == null ? '-' : formatTanggalJam(t);

/// Jawaban tambahan dengan label pertanyaan dari program; id yang pertanyaannya sudah dihapus tampil apa adanya.
List<BarisDetail> _tambahan(Map<String, String> jawaban, List<Pertanyaan> pertanyaan) {
  final label = {for (final q in pertanyaan) q.id: q.label};
  return [for (final e in jawaban.entries) _b(label[e.key] ?? e.key, e.value)];
}

/// Semua data [d] untuk panel detail admin, menurut peran. Bagian tanpa baris tidak dimasukkan.
List<BagianDetail> bagianDetail(PendaftarProgram d, ProgramBimbel program) {
  final data = d.data;
  final bagian = <BagianDetail>[];
  void tambah(String judul, List<BarisDetail> baris) {
    if (baris.isNotEmpty) bagian.add((judul: judul, baris: baris));
  }

  if (data is DataStaf) {
    tambah('Identitas', [_b('Nama', data.nama), _b('Email', d.email), _b('Nomor HP', data.noHp), _b('Alamat', data.alamat), _b('Kota', data.kota)]);
    tambah('Kampus', [_b('Kampus', data.kampus), _b('Jurusan', data.jurusan), _b('Angkatan', data.angkatan)]);
    tambah('Pilihan mapel', [
      _b('Mapel yang dipilih', data.pilihanMapel.map(program.namaMapel).join(', ')),
      _b('Pengalaman mengajar', data.pengalaman),
      _b('Sanggup mengikuti program', _ya(data.kesanggupan)),
    ]);
    tambah('Jawaban tambahan', _tambahan(data.tambahan, program.aturan(d.peran).pertanyaan));
    tambah('Persetujuan', [
      _b('Data pribadi', _ya(data.setuju.data)),
      _b('Rekaman kelas', _ya(data.setuju.rekaman)),
      _b('Tampil di tim pengajar', _ya(data.setuju.tampilTim)),
      _b('Versi kebijakan', data.setuju.versi),
      _b('Disetujui pada', _waktu(data.setuju.pada)),
    ]);
  } else if (data is DataPeserta) {
    tambah('Identitas', [
      _b('Nama', data.nama),
      _b('Email', d.email),
      _b('Nomor HP', data.noHp),
      _b('Tanggal lahir', _tanggalLahir(data.tanggalLahir)),
      _b('Alamat', data.alamat),
      _b('Kota', data.kota),
    ]);
    tambah('Sekolah', [
      _b('Sekolah', data.sekolah),
      _b('Kelas di sekolah', data.kelas),
      _b('SNBP', _labelSnbp[data.eligibleSnbp] ?? '-'),
      if (data.eligibleSnbp == 'ya') _b('Nomor SNBP', data.nomorSnbp),
    ]);
    final wali = data.wali;
    if (wali != null) tambah('Orang tua atau wali', [_b('Nama', wali.nama), _b('Nomor HP', wali.noHp), _b('Hubungan', wali.hubungan)]);
    tambah('Minat kampus dan jurusan', [for (var i = 0; i < data.minat.length; i++) _b('Pilihan ${i + 1}', '${data.minat[i].jurusan} - ${data.minat[i].kampus}')]);
    tambah('Surat motivasi', [_b('Isi surat', data.motivasi)]);
    tambah('Jawaban tambahan', _tambahan(data.tambahan, program.aturan(d.peran).pertanyaan));
    tambah('Persetujuan', [
      _b('Data pribadi', _ya(data.setuju.data)),
      _b('Rekaman kelas', _ya(data.setuju.rekaman)),
      _b('Kontrak belajar', _ya(data.setuju.kontrak)),
      if (data.setuju.waliRekaman != null) _b('Wali setuju rekaman', _ya(data.setuju.waliRekaman!)),
      if (data.setuju.waliFoto != null) _b('Wali setuju foto', _ya(data.setuju.waliFoto!)),
      _b('Versi kebijakan', data.setuju.versi),
      _b('Disetujui pada', _waktu(data.setuju.pada)),
    ]);
  }
  tambah('Pendaftaran', [_b('Mendaftar', _waktu(d.dibuat)), if (d.diputuskanPada != null) _b('Diputuskan', _waktu(d.diputuskanPada))]);
  return bagian;
}
