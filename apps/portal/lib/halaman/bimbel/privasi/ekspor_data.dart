import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_kabar.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart' show PeranProgram, Pertanyaan, ProgramBimbel;
import '../../../data/bimbel/model_sertifikat.dart';
import '../../../data/model.dart';
import '../../../konfigurasi.dart';
import '../../../util/bimbel/kabar.dart' show labelOpsiKabar;
import '../../../util/bimbel/sertifikat.dart' show formatKodeSertifikat, urlVerifikasiSertifikat;
import '../../../util/waktu.dart';
import 'data_saya_provider.dart';

// Membangun berkas JSON "Unduh data saya" di klien dari data yang sudah termuat. Murni (tanpa jaringan). Foto dan isi
// berkas yang diunggah tidak ikut (hanya keterangannya): semuanya hanya terbaca lewat server dan tidak boleh tersimpan di
// berkas yang mudah dibagikan. Jalur Storage juga tidak disertakan. Uid pengurus (jejak tindakan)
// juga tidak disertakan. Materi yang ditulis tentor belum ikut: rules hanya mengizinkan membaca materi per pertemuan, jadi
// materi per penulis tidak bisa dikumpulkan di sini.

String? _waktu(DateTime? t) => t?.toUtc().toIso8601String();

/// Nama berkas unduhan: `data-saya-YYYY-MM-DD.json` menurut tanggal WIB pada [waktu] (jam server).
String namaBerkasDataSaya(DateTime waktu) {
  final w = keWib(waktu);
  String dua(int n) => n.toString().padLeft(2, '0');
  return 'data-saya-${w.year}-${dua(w.month)}-${dua(w.day)}.json';
}

Map<String, Object?> _profil(Pengguna p) => {
  'email': p.email,
  'peranAkun': p.admin ? 'admin' : 'siswa',
  ...p.keSimpan(),
  if (p.setujuPada != null) 'setujuPada': _waktu(p.setujuPada),
};

Map<String, Object?> _keanggotaan(Keanggotaan k) => {
  'programId': k.programId,
  'peran': k.peran.nilai,
  'status': k.status.name,
  'kelas': k.kelas,
  'mapel': k.mapel,
  'nama': k.nama,
  'dibuat': _waktu(k.dibuat),
  'diperbarui': _waktu(k.diperbarui),
};

/// Jawaban satu pertanyaan pendaftaran, tanpa jalur Storage. Label ikut bila pertanyaannya masih ada.
Map<String, Object?> _isianDaftar(IsianKabar i, Pertanyaan? q) {
  final pilihan = i.pilihan;
  final berkas = i.berkas;
  return {
    if (q != null) 'pertanyaan': q.label,
    if (i.teks != null) 'teks': i.teks,
    if (pilihan != null) ...{
      'pilihan': pilihan,
      if (q != null) 'labelPilihan': [for (final id in pilihan) q.opsi.where((o) => o.id == id).firstOrNull?.label ?? id],
    },
    if (berkas != null) 'berkas': {'nama': berkas.nama, 'tipe': berkas.tipe, 'ukuran': berkas.ukuran},
  };
}

Map<String, Object?> _pendaftaran(PendaftarProgram p, ProgramBimbel? program) {
  final data = Map<String, Object?>.of(p.data.keMap());
  final setuju = data['setuju'];
  if (setuju is Map) data['setuju'] = {...setuju, 'pada': _waktu(p.data.setuju.pada)};
  if (p.data.isian.isNotEmpty) {
    final pertanyaan = program?.aturan(p.peran).pertanyaan ?? const <Pertanyaan>[];
    data['isian'] = {
      for (final e in p.data.isian.entries) e.key: _isianDaftar(e.value, pertanyaan.where((q) => q.id == e.key).firstOrNull),
    };
  }
  return {
    'programId': p.programId,
    'jenis': p.jenis.name,
    'peran': p.peran.nilai,
    'status': p.status.name,
    'kelas': p.kelas,
    'catatanDariPanitia': p.catatanAdmin,
    'adaFoto': p.fotoPath.isNotEmpty,
    'dibuat': _waktu(p.dibuat),
    'diperbarui': _waktu(p.diperbarui),
    'diputuskanPada': _waktu(p.diputuskanPada),
    // Kehadiran seminar: waktu dan caranya saja (uid admin yang mencatat bukan data pemilik akun).
    if (p.jenis == JenisProgram.seminar) 'hadirSeminar': p.hadir == null ? null : {'waktu': _waktu(p.hadir!.waktu), 'cara': p.hadir!.cara.nilai},
    'data': data,
  };
}

Map<String, Object?> _skor(Skor s) => {
  'namaTampil': s.nama,
  'kelas': s.kelas,
  'poin': s.poin,
  'hadir': s.hadir,
  'hadirLintasKelas': s.lintas,
  'poinBonus': s.bonus,
  'poinAbstrak': s.abstrak,
  'poinHadiah': s.hadiah,
  'poinKoreksi': s.koreksi,
  'diperbarui': _waktu(s.diperbarui),
};

Map<String, Object?> _absen(Absen a) => {
  'pertemuanId': a.pertemuanId,
  'mapel': a.mapel,
  'fase': a.fase,
  'kelasAsal': a.kelasAsal,
  'kelasPertemuan': a.kelasPertemuan,
  'lintasKelas': a.lintasKelas,
  'waktu': _waktu(a.waktu),
  'dicatatManual': a.manual,
  'poinDasar': a.poinDasar,
  'poinBonus': a.poinBonus,
};

Map<String, Object?> _koreksi(Koreksi k) => {'poin': k.delta, 'alasan': k.alasan, 'waktu': _waktu(k.waktu)};

/// Tanpa uid admin pemberi dan tanpa id kampanye internal.
Map<String, Object?> _hadiah(Hadiah h) => {'judul': h.judul, 'catatan': h.catatan, 'poin': h.poin, 'waktu': _waktu(h.waktu)};

Map<String, Object?> _abstrak(Abstrak a) => {
  'pertemuanId': a.pertemuanId,
  'teks': a.teks,
  'tautan': a.tautan,
  'status': a.status.nilai,
  'catatanPeninjau': a.catatan,
  'poin': a.poin,
  'dibuat': _waktu(a.dibuat),
  'ditinjauPada': _waktu(a.ditinjauPada),
};

/// Satu slot tim pengajar tempat nama saya tampil: kelas, mapel, peran saya, dan nama yang terlihat semua akun portal.
Map<String, Object?> _slotStaf(Slot s, String? uid) {
  final tentor = uid != null && s.tentornya(uid);
  final saya = (tentor ? s.tentor : s.fasilitator).where((o) => o.uid == uid);
  return {
    'slotId': s.id,
    'kelas': s.kelas,
    'mapel': s.mapel,
    'peran': tentor ? PeranProgram.tentor.nilai : PeranProgram.fasilitator.nilai,
    'namaTampil': saya.isEmpty ? '' : saya.first.nama,
  };
}

/// Satu soal bank milik saya dengan isi lengkapnya (kolom isi yang saya tulis). Uid dan nama penulis tidak diulang.
Map<String, Object?> _soalBank(SoalBank s) => {
  'id': s.id,
  'status': s.status.nilai,
  'mapel': s.mapel,
  'catatanDariPanitia': s.catatanAdmin,
  'dibuat': _waktu(s.dibuat),
  'diperbarui': _waktu(s.diperbarui),
  ...s.keMap(),
};

/// Isian satu pertanyaan. Pilihan memuat id opsi dan labelnya bila kabar masih terbaca; berkas hanya keterangannya.
Map<String, Object?> _isian(IsianKabar i, PertanyaanKabar? q) {
  final pilihan = i.pilihan;
  final berkas = i.berkas;
  if (pilihan != null) {
    return {
      'pilihan': pilihan,
      if (q != null) 'labelPilihan': [for (final id in pilihan) labelOpsiKabar(q, id)],
    };
  }
  if (berkas != null) return {'berkas': {'nama': berkas.nama, 'tipe': berkas.tipe, 'ukuran': berkas.ukuran}};
  return {'teks': i.teks ?? ''};
}

/// Satu jawaban formulir kabar, tanpa uid dan tanpa jalur berkas.
Map<String, Object?> _jawabanKabar(JawabanKabarSaya j) {
  final pertanyaan = j.kabar?.formulir?.pertanyaan ?? const <PertanyaanKabar>[];
  PertanyaanKabar? cari(String id) {
    for (final q in pertanyaan) {
      if (q.id == id) return q;
    }
    return null;
  }

  return {
    'programId': j.programId,
    'kabarId': j.jawaban.kabarId,
    'judulKabar': j.kabar?.judul,
    'dikirim': _waktu(j.jawaban.dikirim),
    'diperbarui': _waktu(j.jawaban.diperbarui),
    'isian': {
      for (final e in j.jawaban.isian.entries)
        e.key: {
          if (cari(e.key) != null) 'pertanyaan': cari(e.key)!.label,
          ..._isian(e.value, cari(e.key)),
        },
    },
  };
}

Map<String, Object?> _bacaanKabar(BacaanKabar b) => {'terakhirDilihat': _waktu(b.terakhirDilihat), 'dikonfirmasi': b.dikonfirmasi};

/// Satu sertifikat: hanya datanya, tanpa tautan berkas (tautan diberikan saat sertifikat dibuka).
Map<String, Object?> _sertifikat(Sertifikat s) => {
  'kode': formatKodeSertifikat(s.kode),
  'urlVerifikasi': urlVerifikasiSertifikat(s.kode),
  'programId': s.programId,
  'judulProgram': s.judulProgram,
  'peran': s.peran,
  'kelas': s.kelas,
  'nama': s.nama,
  'nomor': s.nomor,
  'peranLabel': s.peranLabel,
  'keterangan': s.keterangan,
  'periode': s.periode,
  'terbit': s.terbit,
  'status': s.status.nilai,
  'alasanCabut': s.alasanCabut,
  'dicabutPada': _waktu(s.dicabutPada),
  'adaBerkas': s.adaBerkas,
  'surveiTerpenuhi': _waktu(s.syaratTerpenuhi),
  'tambahan': s.tambahan,
  'dibuat': _waktu(s.dibuat),
};

Map<String, Object?> _sesi(Sesi s, Map<String, String> judul) => {
  'ujianId': s.ujianId,
  'judul': judul[s.ujianId],
  'selesai': s.selesai,
  'percobaanAdmin': s.uji,
  'subtesSelesai': s.subtesSelesai,
  'totalBenar': s.totalBenar,
  'skorRata': s.skorRata,
  'catatanPengawasan': s.pelanggaran,
  'hasilPerSubtes': {
    for (final e in s.hasil.entries) e.key: {'benar': e.value.benar, 'kosong': e.value.kosong, 'jumlah': e.value.jumlah, 'skor': e.value.skor},
  },
};

/// Isi berkas unduhan sebagai JSON berindentasi. [waktu] = jam server saat mengunduh. Bagian yang gagal dimuat tidak
/// disertakan dan namanya dicatat di `bagianGagalDimuat`.
/// [adaFotoAkun] = ada foto profil (A-141); null bila belum bisa diketahui (kunci itu tidak ditulis).
String bangunJsonDataSaya(DataSaya d, {required DateTime waktu, required String versiPortal, bool? adaFotoAkun}) {
  final catatanLain = d.catatanProgramLain;
  final peta = <String, Object?>{
    'judul': 'Data saya di ${Konfigurasi.namaPortal}',
    'diunduhPada': _waktu(waktu),
    'versiPortal': versiPortal,
    'versiKebijakan': Kontrak.versiKebijakan,
    'catatan':
        'Berkas ini dibuat di perangkatmu dari data yang tampil di halaman Data saya. Foto dan isi berkas yang kamu unggah tidak '
        'disertakan; yang ikut hanya keterangannya.${catatanLain == null ? '' : ' $catatanLain'}',
    if (d.pengguna.hasValue) 'profil': d.pengguna.value == null ? null : _profil(d.pengguna.value!),
    'adaFotoAkun': ?adaFotoAkun,
    if (d.keanggotaan.hasValue) 'keanggotaan': d.anggota == null ? null : _keanggotaan(d.anggota!),
    if (d.pendaftar.hasValue) 'pendaftaran': d.pendaftar.value == null ? null : _pendaftaran(d.pendaftar.value!, d.program),
    if (d.skor.hasValue) 'poin': d.skor.value == null ? null : _skor(d.skor.value!),
    if (d.absen.hasValue) 'riwayatHadir': [for (final a in d.absen.value!) _absen(a)],
    if (d.koreksi.hasValue) 'koreksiPoin': [for (final k in d.koreksi.value!) _koreksi(k)],
    if (d.hadiah.hasValue) 'hadiahPoin': [for (final h in d.hadiah.value!) _hadiah(h)],
    if (d.abstrak.hasValue) 'abstrak': [for (final a in d.abstrak.value!) _abstrak(a)],
    if (d.slotStaf.hasValue) 'namaDiTimPengajar': [for (final s in d.slotStaf.value!) _slotStaf(s, d.uid)],
    if (d.soalBank.hasValue) 'soalBank': [for (final s in d.soalBank.value!) _soalBank(s)],
    if (d.tryout.hasValue) 'tryout': [for (final s in d.tryout.value!) _sesi(s, d.judulUjian)],
    if (d.pendaftaranLain.hasValue) 'pendaftaranLain': [for (final p in d.pendaftaranLain.value!) _pendaftaran(p, d.programLain[p.programId])],
    if (d.jawabanKabar.hasValue) 'jawabanFormulir': [for (final j in d.jawabanKabar.value!) _jawabanKabar(j)],
    if (d.bacaanKabar.hasValue) 'bacaanKabar': d.bacaanKabar.value == null ? null : _bacaanKabar(d.bacaanKabar.value!),
    if (d.sertifikat.hasValue) 'sertifikat': [for (final s in d.sertifikat.value!) _sertifikat(s)],
    'bagianGagalDimuat': d.bagianGagal,
  };
  return const JsonEncoder.withIndent('  ').convert(peta);
}
