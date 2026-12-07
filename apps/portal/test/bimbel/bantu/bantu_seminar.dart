import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;

import 'fixture_bimbel.dart';

// Pembantu tes absen seminar: program seminar dan pendaftar seminar dari fixture bersama, dengan nama, sekolah, status,
// dan kehadiran yang bisa diganti.

/// Id program semua fixture seminar.
const String idSeminar = 'seminar-1';

/// Judul fixture seminar.
const String judulSeminar = 'Seminar Contoh';

/// Saat absen fixture "seminar dengan absen dibuka" terbuka: 08.00 WIB di hari acara (absen sampai 12.00 WIB).
final DateTime sekarangSeminar = DateTime.utc(2027, 3, 6, 1);

/// `pendaftaran` seminar yang menerima semua jenjang.
const Map<String, Object?> pendaftaranSemuaJenjang = {
  'peserta': {'info': '', 'pertanyaan': <Object?>[], 'jenjang': ['sma', 'gapYear', 's1', 's2']},
};

/// Program seminar dari fixture [nama]; bawaan absennya sedang dibuka. [timpa] mengganti kolom dokumen.
ProgramBimbel seminarContoh({String nama = 'seminar dengan absen dibuka', Map<String, Object?> timpa = const {}}) {
  final k = kasusSah('program').firstWhere((k) => k.nama == nama);
  final data = Map<String, dynamic>.from(k.data);
  // Fixture seminar lama belum punya jenjang; tanpa jenjang pendaftaran belum dibuka.
  data['pendaftaran'] ??= pendaftaranSemuaJenjang;
  data.addAll(timpa);
  return ProgramBimbel.dariMap(k.id, data);
}

/// Seminar terbit yang absennya belum pernah dibuka.
ProgramBimbel seminarBelumAbsen() => seminarContoh(nama: 'seminar lama dengan kuota besar');

/// Pendaftar seminar dengan [uid] dan [nama]. Bawaan: diterima dan belum hadir. [hadir] mengisi kehadiran.
PendaftarProgram pendaftarSeminar({
  required String uid,
  required String nama,
  String sekolah = 'SMA Contoh 1',
  StatusPendaftar status = StatusPendaftar.diterima,
  ({DateTime waktu, CaraHadir cara})? hadir,
}) {
  final k = kasusSah('pendaftar').firstWhere((k) => k.nama == 'seminar belum hadir dengan penghitung coba');
  final data = Map<String, dynamic>.from(k.data)
    ..['uid'] = uid
    ..['email'] = '$uid@contoh.id'
    ..['status'] = status.name
    ..remove('hadir')
    ..remove('coba');
  data['data'] = Map<String, dynamic>.from(data['data'] as Map)
    ..['nama'] = nama
    ..['sekolah'] = sekolah;
  if (hadir != null) {
    data['hadir'] = {'waktu': Timestamp.fromDate(hadir.waktu), 'cara': hadir.cara.nilai, if (hadir.cara == CaraHadir.manual) 'olehUid': uidAdminContoh};
  }
  return PendaftarProgram.dariMap(uid, data, programIdInduk: idSeminar);
}

/// Daftar pendaftar seminar contoh: dua hadir (QR dan dicatat admin), dua belum hadir, dan satu menunggu.
List<PendaftarProgram> pendaftarSeminarContoh() => [
  pendaftarSeminar(uid: 'u-ani', nama: 'Ani Lestari', sekolah: 'SMA Negeri 1', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr)),
  pendaftarSeminar(uid: 'u-budi', nama: 'Budi Santoso', sekolah: 'SMA Negeri 2', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 25), cara: CaraHadir.manual)),
  pendaftarSeminar(uid: 'u-citra', nama: 'Citra Dewi', sekolah: 'SMA Negeri 3'),
  pendaftarSeminar(uid: 'u-dodi', nama: 'Dodi Pratama', sekolah: 'MA Contoh'),
  pendaftarSeminar(uid: 'u-eka', nama: 'Eka Putri', sekolah: 'SMK Contoh', status: StatusPendaftar.menunggu),
];
