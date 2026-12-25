import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show CaraHadir;
import 'package:portal/data/model.dart' show JenisProgram;
import 'package:portal/halaman/bimbel/daftar/form/kartu_status.dart';

import '../bantu/bantu_seminar.dart';

// Pendaftar yang ditolak tidak bisa mendaftar ulang di program yang sama (server: GALAT_DITOLAK). Keputusan pemilik
// no. 9 di docs/rilis-bimbel.md: aturan itu diumumkan lewat pesan status, bersama jalan untuk menghubungi panitia.

PendaftarProgram _pendaftar(String status, {String jenis = 'bimbel', String peran = 'peserta'}) =>
    PendaftarProgram.dariMap('u1', {'programId': 'p1', 'jenis': jenis, 'peran': peran, 'status': status});

void main() {
  for (final (jenis, peran) in [('bimbel', 'peserta'), ('bimbel', 'tentor'), ('seminar', 'peserta')]) {
    test('$jenis $peran ditolak: pesan menyebut tidak bisa mendaftar lagi dan meminta menghubungi panitia', () {
      final p = _pendaftar('ditolak', jenis: jenis, peran: peran);
      final pesan = pesanStatusDaftar(p, JenisProgram.dari(jenis));
      expect(pesan, startsWith('Mohon maaf, pendaftaranmu'));
      expect(pesan, contains('tidak diterima.'));
      expect(pesan, contains('Kamu tidak bisa mendaftar lagi di program ini.'));
      expect(pesan, contains('hubungi panitia'));
    });
  }

  test('seminar diterima: sebelum hadir ditunggu di acara, sesudah hadir diberi terima kasih', () {
    expect(pesanStatusDaftar(_pendaftar('diterima', jenis: 'seminar'), JenisProgram.seminar), 'Kamu sudah terdaftar. Sampai jumpa di acara!');
    final hadir = pendaftarSeminar(uid: 'u1', nama: 'Ani', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.manual));
    expect(pesanStatusDaftar(hadir, JenisProgram.seminar), 'Kamu sudah hadir. Terima kasih sudah datang.');
  });

  test('sesudah program selesai: seminar tidak lagi berkata sampai jumpa, dan yang belum diputuskan tidak lagi "sedang ditinjau" (A-199)', () {
    expect(pesanStatusDaftar(_pendaftar('diterima', jenis: 'seminar'), JenisProgram.seminar, selesai: true), 'Seminar ini sudah selesai.');
    final hadir = pendaftarSeminar(uid: 'u1', nama: 'Ani', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.manual));
    expect(pesanStatusDaftar(hadir, JenisProgram.seminar, selesai: true), 'Kamu sudah hadir. Terima kasih sudah datang.');
    for (final jenis in JenisProgram.values) {
      expect(pesanStatusDaftar(_pendaftar('menunggu', jenis: jenis.name), jenis, selesai: true), 'Program ini selesai sebelum pendaftaranmu sempat diputuskan panitia.');
    }
    expect(pesanStatusDaftar(_pendaftar('diterima'), JenisProgram.bimbel, selesai: true), 'Kamu diterima. Pembagian kelas akan diumumkan panitia.');
  });

  test('status lain tidak menyebut larangan mendaftar lagi', () {
    for (final status in ['menunggu', 'diterima']) {
      expect(pesanStatusDaftar(_pendaftar(status), JenisProgram.bimbel), isNot(contains('tidak bisa mendaftar lagi')), reason: status);
    }
  });
}
