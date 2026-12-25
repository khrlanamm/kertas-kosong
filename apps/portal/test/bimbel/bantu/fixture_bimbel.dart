import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart' show ThemeData;
import 'package:portal/data/wilayah.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import 'package:portal/data/bimbel/providers_sertifikat.dart' show repoSertifikatProvider;
import 'package:portal/data/model.dart' show Pendaftar;
import 'package:portal/data/providers.dart' show authProvider;
import 'package:portal/layanan/bimbel/repo_bimbel.dart';
import 'package:portal/tema.dart' show keluargaFont;

import 'fake_fungsi_bimbel.dart';
import 'fake_repo_bimbel.dart';
import 'fake_repo_sertifikat.dart';

// Fixture bimbel untuk tes UI: membaca contoh dokumen bersama tes TypeScript (functions/test/fixtures/bimbel/*.json, dijalankan
// dari apps/portal) menjadi model Dart, ditambah pembantu `overrideBimbel` untuk `ProviderScope`.
//
// Contoh:
//   final repo = FakeRepoBimbel()..isiProgram(idProgramContoh, programContoh());
//   await tester.pumpWidget(ProviderScope(overrides: overrideBimbel(repo: repo, uid: uidPesertaContoh), child: ...));

/// Daftar wilayah kecil pengganti aset.
const Wilayah wilayahContoh = Wilayah(
  provinsi: {
    'Jawa Timur': ['Kota Contoh', 'Kabupaten Contoh'],
    'Jawa Tengah': ['Kota Lain'],
  },
  negara: ['Malaysia', 'Singapura'],
);

const String idProgramContoh = 'prog-uji-2027';
const String uidPesertaContoh = 'uid-peserta-2';
const String uidPeserta1Contoh = 'uid-peserta-1';
const String uidTentorContoh = 'uid-tentor-1';
const String uidFasilitatorContoh = 'uid-fasil-1';
const String uidAdminContoh = 'uid-admin-1';

/// Ubah penanda waktu `{"_t": "<ISO>"}` menjadi `Timestamp` secara rekursif, seperti `Timestamp` dari Firestore.
Object? hidrasi(Object? v) {
  if (v is Map) {
    if (v.length == 1 && v['_t'] is String) return Timestamp.fromDate(DateTime.parse(v['_t'] as String));
    return {for (final e in v.entries) e.key as String: hidrasi(e.value)};
  }
  if (v is List) return [for (final e in v) hidrasi(e)];
  return v;
}

/// Isi berkas fixture bersama (tanpa `.json`), sudah di-decode.
Map<String, dynamic> muatFixture(String berkas) =>
    jsonDecode(File('../../functions/test/fixtures/bimbel/$berkas.json').readAsStringSync()) as Map<String, dynamic>;

/// Satu contoh dokumen sah: nama kasus, id dokumen, dan isinya (waktu sudah menjadi `Timestamp`).
typedef KasusFixture = ({String nama, String id, Map<String, dynamic> data});

List<KasusFixture> kasusSah(String berkas) => [
  for (final k in muatFixture(berkas)['sah'] as List)
    (nama: k['nama'] as String, id: k['id'] as String, data: Map<String, dynamic>.from(hidrasi(k['data']) as Map)),
];

/// Contoh sah berdasarkan [nama] kasus, atau yang pertama bila [nama] null.
KasusFixture _pilih(String berkas, String? nama) {
  final semua = kasusSah(berkas);
  if (nama == null) return semua.first;
  return semua.firstWhere((k) => k.nama == nama, orElse: () => throw StateError('Fixture $berkas "$nama" tidak ada. Pilihan: ${semua.map((k) => k.nama).join('; ')}'));
}

/// Program bimbel contoh; bawaan: "bimbel lengkap 7 mapel 2 kelas 3 fase" (terbit, program uji, 42 pertemuan).
ProgramBimbel programContoh({String? nama, String? id}) {
  final k = _pilih('program', nama);
  return ProgramBimbel.dariMap(id ?? k.id, k.data);
}

PendaftarProgram pendaftarContoh({String? nama}) {
  final k = _pilih('pendaftar', nama);
  return PendaftarProgram.dariMap(k.id, k.data, programIdInduk: idProgramContoh);
}

Keanggotaan keanggotaanContoh({String? nama}) {
  final k = _pilih('keanggotaan', nama);
  return Keanggotaan.dariMap(k.id, k.data);
}

/// Keanggotaan peserta diterima di kelas A.
Keanggotaan keanggotaanPesertaContoh() => keanggotaanContoh(nama: 'peserta diterima berkelas');

/// Keanggotaan tentor diterima (mapel pk dan pm).
Keanggotaan keanggotaanTentorContoh() => keanggotaanContoh(nama: 'tentor diterima dengan mapel dari slot');

Slot slotContoh({String? nama}) {
  final k = _pilih('slot', nama);
  return Slot.dariMap(k.id, k.data);
}

Pertemuan pertemuanContoh({String? nama}) {
  final k = _pilih('pertemuan', nama);
  return Pertemuan.dariMap(k.id, k.data);
}

Meet meetContoh({String? nama}) {
  final k = _pilih('meet', nama);
  return Meet.dariMap(k.id, k.data);
}

Materi materiContoh({String? nama}) {
  final k = _pilih('materi', nama);
  return Materi.dariMap(k.id, k.data);
}

Absen absenContoh({String? nama}) {
  final k = _pilih('absen', nama);
  return Absen.dariMap(k.id, k.data);
}

Skor skorContoh({String? nama}) {
  final k = _pilih('skor', nama);
  return Skor.dariMap(k.id, k.data);
}

Koreksi koreksiContoh({String? nama}) {
  final k = _pilih('koreksi', nama);
  return Koreksi.dariMap(k.id, k.data);
}

Abstrak abstrakContoh({String? nama}) {
  final k = _pilih('abstrak', nama);
  return Abstrak.dariMap(k.id, k.data);
}

SoalBank soalBankContoh({String? nama}) {
  final k = _pilih('bank-soal', nama);
  return SoalBank.dariMap(k.id, k.data);
}

CatatanInternal catatanInternalContoh({String? nama}) {
  final k = _pilih('catatan-internal', nama);
  return CatatanInternal.dariMap(k.id, k.data);
}

// ---------------------------------------------------------------------------------------------
// Akun palsu dan override

/// `User` Firebase palsu yang hanya tahu [uid] (dan [email]); anggota lain melempar saat dipakai.
class UserPalsu implements User {
  UserPalsu(this.uid, {this.email = 'palsu@contoh.id'});

  @override
  final String uid;

  @override
  final String? email;

  @override
  String? get displayName => null;

  @override
  bool get emailVerified => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Override `authProvider`: akun masuk dengan [uid], atau tidak ada akun bila [uid] null.
Override authPalsu(String? uid) => authProvider.overrideWith((ref) => Stream<User?>.value(uid == null ? null : UserPalsu(uid)));

/// Notifier jam server tanpa jaringan dan timer: jam tetap di [sekarang] (atau bergerak bila [jam] diberikan).
class JamServerTetap extends JamServerNotifier {
  JamServerTetap(this._jam);

  final DateTime Function() _jam;

  @override
  JamServer build() => JamServer(_jam);
}

/// Override jam server: waktu server tetap di [sekarang] sehingga tampilan hitung mundur dan status pertemuan deterministik.
Override jamTetap(DateTime sekarang) => jamServerProvider.overrideWith(() => JamServerTetap(() => sekarang));

/// Override `detakDetikProvider` menjadi satu detak di [sekarang] (tanpa timer berulang).
Override detakTetap(DateTime sekarang) => detakDetikProvider.overrideWith((ref) => Stream<DateTime>.value(sekarang));

/// Tema aplikasi untuk layar yang dipasang lewat pembantu tes (`pasang*`). Null (bawaan) memakai tema bawaan Flutter seperti
/// sebelumnya; alat potret layar lokal mengisinya dengan `buatTema()` supaya gambar sama dengan portal asli.
ThemeData? temaUji;

/// Memuat font portal asli untuk tes yang mengukur teks: lebarnya menjadi seperti di browser (font bawaan tes selebar 1 em
/// per huruf). Hanya dipakai layar bertema `buatTema()`. Panggil di `setUpAll`: di dalam `testWidgets` pembacaan berkasnya
/// tidak pernah selesai.
Future<void> muatFontPortal() async {
  final pemuat = FontLoader(keluargaFont);
  for (final berkas in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    pemuat.addFont(File('assets/fonts/PlusJakartaSans-$berkas.ttf').readAsBytes().then(ByteData.sublistView));
  }
  await pemuat.load();
}

/// Kumpulan override standar untuk tes layar bimbel. Semua bagian opsional; yang tidak diberikan memakai nilai asli,
/// jadi berikan minimal [repo] dan [fungsi] agar tidak menyentuh Firebase.
///
/// Dengan akun, pendaftaran milik sendiri untuk kabar (lonceng di `MenuAkun`) dibaca dari [pendaftaranKabar] (bawaan
/// kosong), bukan dari repo lama yang menyentuh Firebase. Repo sertifikat selalu diganti: bawaannya [FakeRepoSertifikat]
/// tanpa sertifikat (kartu sertifikat di halaman program, Beranda, dan Data saya membacanya).
List<Override> overrideBimbel({
  FakeFungsiBimbel? fungsi,
  FakeRepoBimbel? repo,
  String? uid,
  bool akun = true,
  DateTime? sekarang,
  List<Pendaftar> pendaftaranKabar = const [],
  Stream<List<Pendaftar>>? aliranPendaftaranKabar,
  FakeRepoSertifikat? sertifikat,
}) => [
  if (fungsi != null) fungsiBimbelProvider.overrideWithValue(fungsi),
  if (repo != null) repoBimbelProvider.overrideWithValue(repo),
  repoSertifikatProvider.overrideWithValue(sertifikat ?? FakeRepoSertifikat()),
  if (akun) authPalsu(uid),
  if (akun) pendaftaranKabarSayaProvider.overrideWith((ref) => aliranPendaftaranKabar ?? Stream<List<Pendaftar>>.value(pendaftaranKabar)),
  if (sekarang != null) ...[jamTetap(sekarang), detakTetap(sekarang)],
  // Pemuatan aset tidak selesai di jam palsu tes widget; formulir profil memakai daftar kecil ini.
  wilayahProvider.overrideWith((ref) => wilayahContoh),
];
