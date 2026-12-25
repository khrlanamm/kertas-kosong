import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kabar.dart' show IsianKabar;
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/bimbel/privasi/data_saya_provider.dart';
import 'package:portal/halaman/bimbel/privasi/halaman_data_saya.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/fungsi.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fake_repo_sertifikat.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';

// Pembantu bersama tes layar privasi: data contoh lengkap, fungsi lama dan auth palsu, pencatat unduhan, dan router kecil.

/// PNG 1x1 yang sah, untuk tes foto.
const String pngKecilBase64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

const String uidSaya = uidPesertaContoh;

/// Pengganti `LayananFungsi` (fungsi lama): hanya `hapusAkunSaya` yang hidup.
class FungsiLamaPalsu implements LayananFungsi {
  int hapusDipanggil = 0;
  Object? galat;
  Completer<void>? tahan;

  @override
  Future<void> hapusAkunSaya() async {
    hapusDipanggil++;
    if (tahan != null) await tahan!.future;
    if (galat != null) throw galat!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pengganti `LayananAuth`: mencatat `keluar` dan `keluarTetapKeTujuan`.
class AuthLayananPalsu implements LayananAuth {
  int keluarDipanggil = 0;
  int keluarTetapDipanggil = 0;

  @override
  Future<void> keluar() async => keluarDipanggil++;

  @override
  Future<void> keluarTetapKeTujuan() async => keluarTetapDipanggil++;

  @override
  bool get baruKeluar => false;

  @override
  bool get daftarLagi => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pengganti `unduhTeks`: menyimpan semua unduhan.
class PencatatUnduhan {
  final List<({String nama, String isi, String mime})> daftar = [];
  Object? galat;

  Future<void> panggil(String namaBerkas, String isi, {String mime = 'text/plain'}) async {
    if (galat != null) throw galat!;
    daftar.add((nama: namaBerkas, isi: isi, mime: mime));
  }
}

/// Jawaban panjang pertanyaan "asal" di formulir pendaftaran fixture.
const String jawabanAsal = 'JAWABAN-ASAL-LENGKAP: saya tahu dari kakak kelas yang ikut tahun lalu dan menyarankan saya mendaftar.';

/// Peserta SMA di bawah 18 tahun.
PendaftarProgram pendaftarPeserta({
  String pid = idProgramContoh,
  String uid = uidSaya,
  StatusPendaftar status = StatusPendaftar.diterima,
  String foto = 'foto/prog/uid/formal',
  Map<String, IsianKabar> isian = const {'asal': IsianKabar.teks(jawabanAsal)},
  JenisProgram jenis = JenisProgram.bimbel,
  PeranProgram peran = PeranProgram.peserta,
}) => PendaftarProgram(
  uid: uid,
  programId: pid,
  email: 'rani@contoh.id',
  jenis: jenis,
  peran: peran,
  status: status,
  kelas: 'A',
  fotoPath: foto,
  catatanAdmin: 'Silakan cek jadwal kelas.',
  dibuat: DateTime.utc(2027, 1, 10, 3),
  diputuskanPada: DateTime.utc(2027, 1, 12, 3),
  data: DataPendaftar(
    nama: 'Rani Contoh',
    noHp: '081200000001',
    instagram: 'rani.contoh',
    tanggalLahir: '2009-05-17',
    provinsi: 'Jawa Timur',
    kota: 'Kota Contoh',
    alamat: 'Jalan Contoh Nomor 1, Kota Contoh',
    kodePos: '61155',
    jenjang: Kontrak.jenjangSma,
    sekolah: 'SMA Contoh 1',
    kelas: 'XII',
    minat: const [Minat('Universitas Contoh', 'Teknik Contoh')],
    isian: isian,
    setuju: Persetujuan(data: true, rekaman: true, kontrak: true, izinOrangTua: true, versi: Kontrak.versiKebijakan, pada: DateTime.utc(2027, 1, 10, 3)),
  ),
);

/// Tentor mahasiswa S1.
PendaftarProgram pendaftarTentor() => PendaftarProgram(
  uid: uidTentorContoh,
  programId: idProgramContoh,
  email: 'tentor@contoh.id',
  peran: PeranProgram.tentor,
  status: StatusPendaftar.diterima,
  fotoPath: 'foto/prog/uid/formal',
  dibuat: DateTime.utc(2027, 1, 5, 3),
  data: DataPendaftar(
    nama: 'Tentor Contoh',
    noHp: '081200000003',
    instagram: 'tentor.contoh',
    tanggalLahir: '2004-03-02',
    provinsi: 'Jawa Timur',
    kota: 'Kota Contoh',
    alamat: 'Jalan Contoh Nomor 3',
    kodePos: '61155',
    jenjang: Kontrak.jenjangS1,
    kampus: 'Universitas Contoh',
    fakultas: 'Fakultas Contoh',
    jurusan: 'Matematika',
    angkatan: '2023',
    pilihanMapel: const ['pk', 'pm'],
    pengalaman: 'Mengajar privat dua tahun.',
    kesanggupan: true,
    setuju: Persetujuan(data: true, rekaman: true, tampilTim: true, versi: Kontrak.versiKebijakan, pada: DateTime.utc(2027, 1, 5, 3)),
  ),
);

List<Absen> absenSaya() => [
  Absen(id: 'A_pu_1_$uidSaya', uid: uidSaya, pertemuanId: 'A_pu_1', mapel: 'pu', fase: 1, kelasAsal: 'A', kelasPertemuan: 'A', waktu: DateTime.utc(2027, 2, 1, 3), poinDasar: 10, poinBonus: 2),
  Absen(id: 'B_pk_1_$uidSaya', uid: uidSaya, pertemuanId: 'B_pk_1', mapel: 'pk', fase: 1, kelasAsal: 'A', kelasPertemuan: 'B', lintasKelas: true, manual: true, waktu: DateTime.utc(2027, 2, 3, 3), poinDasar: 10),
];

Skor skorSaya() => const Skor(uid: uidSaya, nama: 'Rani C.', kelas: 'A', poin: 42, hadir: 2, lintas: 1, bonus: 2, abstrak: 5, koreksi: -1);

List<Skor> peringkatContoh() => const [
  Skor(uid: 'uid-lain-1', nama: 'Budi S.', kelas: 'A', poin: 50, hadir: 3),
  Skor(uid: uidSaya, nama: 'Rani C.', kelas: 'A', poin: 42, hadir: 2),
  Skor(uid: 'uid-lain-2', nama: 'Cici D.', kelas: 'B', poin: 10, hadir: 1),
];

Koreksi koreksiSaya() => Koreksi(id: 'k1', uid: uidSaya, delta: -1, alasan: 'KOREKSI-ALASAN telat absen', waktu: DateTime.utc(2027, 2, 5, 3));

Hadiah hadiahSaya() => Hadiah(
  id: 'kam-1_$uidSaya',
  uid: uidSaya,
  kampanyeId: 'kam-1',
  judul: 'HADIAH-JUDUL Juara Tryout',
  catatan: 'HADIAH-CATATAN Peringkat 1',
  poin: 25,
  olehUid: 'uid-admin-RAHASIA',
  waktu: DateTime.utc(2027, 2, 6, 3),
);

Abstrak abstrakSaya() => Abstrak(
  id: 'A_pu_2_$uidSaya',
  uid: uidSaya,
  pertemuanId: 'A_pu_2',
  teks: 'ABSTRAK-TEKS ringkasan pertemuan yang saya tonton lewat rekaman.',
  status: StatusAbstrak.diterima,
  poin: 5,
  dibuat: DateTime.utc(2027, 2, 10, 3),
);

Sesi sesiContoh() => const Sesi(id: 's1', uid: uidSaya, ujianId: 'u1', selesai: true, totalBenar: 31, skorRata: 612.5);

Ujian ujianContoh() => Ujian(id: 'u1', judul: 'Tryout UTBK Contoh', terbit: true, buka: DateTime.utc(2027, 1, 1), tutup: DateTime.utc(2027, 12, 1));

/// Isi repo dengan peserta diterima yang punya semua jenis data.
void isiLengkap(FakeRepoBimbel repo, {Keanggotaan? anggota, PendaftarProgram? pendaftar}) {
  final a = anggota ?? anggotaDiterima(PeranProgram.peserta);
  repo
    ..isiKeanggotaan(a.uid, a)
    ..isiProgram(a.programId, programContoh())
    ..isiPendaftarSaya(a.programId, a.uid, pendaftar ?? pendaftarPeserta())
    ..isiSkorSaya(a.programId, a.uid, skorSaya())
    ..isiAbsenSaya(a.programId, a.uid, absenSaya())
    ..isiKoreksiSaya(a.programId, a.uid, [koreksiSaya()])
    ..isiHadiahSaya(a.programId, a.uid, [hadiahSaya()])
    ..isiAbstrakSaya(a.programId, a.uid, [abstrakSaya()])
    ..isiPeringkat(a.programId, peringkatContoh())
    ..isiJawabanSaya(a.programId, a.uid, const [])
    ..isiBacaanKabar(a.uid, null);
}

/// Isi repo untuk akun tanpa keanggotaan (admin atau siswa yang belum mendaftar).
void isiKosong(FakeRepoBimbel repo, {String uid = uidSaya}) => repo.isiKeanggotaan(uid, null);

Override sesiPalsu(List<Sesi> daftar) => sesiSayaProvider.overrideWith((ref) => Stream<List<Sesi>>.value(daftar));
Override ujianPalsu(List<Ujian> daftar) => ujianTerbitProvider.overrideWith((ref) => Stream<List<Ujian>>.value(daftar));
Override pendaftaranLamaPalsu(List<Pendaftar> daftar) => pendaftaranSayaProvider.overrideWith((ref) => Stream<List<Pendaftar>>.value(daftar));

/// Pendaftaran gaya lama (hanya untuk menemukan id program lain).
Pendaftar pendaftarLama(String pid) => Pendaftar(
  uid: uidSaya,
  programId: pid,
  email: 'rani@contoh.id',
  status: StatusPendaftar.menunggu,
  data: const Pengguna(uid: uidSaya, nama: 'Rani Contoh', email: 'rani@contoh.id', peran: Peran.siswa),
);

GoRouter routerData({String awal = '/data-saya'}) => GoRouter(
  initialLocation: awal,
  routes: [
    GoRoute(path: '/data-saya', builder: (context, state) => HalamanDataSaya(bagian: state.uri.queryParameters['bagian'])),
    for (final p in ['/daftar', '/masuk', '/beranda', '/profil'])
      GoRoute(path: p, builder: (context, state) => Scaffold(appBar: AppBar(), body: Center(child: Text('tujuan $p')))),
    GoRoute(path: '/program/:id', builder: (context, state) => Scaffold(appBar: AppBar(), body: Center(child: Text('program ${state.pathParameters['id']}')))),
  ],
);

class HasilPasang {
  HasilPasang({required this.repo, required this.fungsi, required this.lama, required this.auth, required this.unduhan, required this.router});

  final FakeRepoBimbel repo;
  final FakeFungsiBimbel fungsi;
  final FungsiLamaPalsu lama;
  final AuthLayananPalsu auth;
  final PencatatUnduhan unduhan;
  final GoRouter router;
}

/// Pasang `HalamanDataSaya` dengan semua provider diganti. [isi] mengisi repo; tanpa [isi], repo dibiarkan kosong (memuat).
Future<HasilPasang> pasangDataSaya(
  WidgetTester tester, {
  void Function(FakeRepoBimbel repo)? isi,
  bool admin = false,
  List<Sesi> sesi = const [],
  List<Ujian> ujian = const [],
  List<Pendaftar> pendaftaranLama = const [],
  FakeFungsiBimbel? fungsi,
  FungsiLamaPalsu? lama,
  AuthLayananPalsu? auth,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  Pengguna? pengguna,
  bool tanpaProfil = false,
  bool profilMemuat = false,
  List<Override> tambahan = const [],
  FakeRepoSertifikat? sertifikat,
  bool soalBankMemuat = false,
  String awal = '/data-saya',
}) async {
  final repo = FakeRepoBimbel();
  addTearDown(repo.tutup);
  // Soal bank dibaca untuk setiap akun (admin juga menulis soal); bawaannya kosong, kecuali tes memintanya terus memuat.
  if (!soalBankMemuat) repo.isiBankSoalSaya(uidSaya, const []);
  // Kabar: tanpa jawaban dan tanpa catatan baca, kecuali [isi] mengisinya (isi belakangan menimpa). Tanpa ini bagian kabar
  // terus memuat dan tombol unduh tidak pernah aktif.
  repo.isiBacaanKabar(uidSaya, null);
  for (final pid in {idProgramContoh, for (final p in pendaftaranLama) p.programId}) {
    repo.isiJawabanSaya(pid, uidSaya, const []);
  }
  isi?.call(repo);
  final f = fungsi ?? FakeFungsiBimbel();
  // Foto Profil (dimuat saat tombolnya ditekan dan saat mengunduh): bawaannya ada, kecuali tes memprogram sendiri.
  if (!f.diprogram(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun)) {
    f.atur(Kontrak.callableAmbilFoto, {'ada': true, 'tipe': 'image/png', 'base64': pngKecilBase64}, aksi: Kontrak.aksiAmbilFotoAkun);
  }
  final l = lama ?? FungsiLamaPalsu();
  final a = auth ?? AuthLayananPalsu();
  final unduhan = PencatatUnduhan();
  final router = routerData(awal: awal);
  await pasangRouter(
    tester,
    router,
    [
      ...overrideBimbel(fungsi: f, repo: repo, uid: uidSaya, sekarang: waktuAktif, sertifikat: sertifikat),
      if (profilMemuat) penggunaProvider.overrideWith((ref) => Completer<Pengguna?>().future.asStream()) else penggunaPalsu(tanpaProfil ? null : (pengguna ?? penggunaContoh(admin: admin))),
      sesiPalsu(sesi),
      ujianPalsu(ujian),
      pendaftaranLamaPalsu(pendaftaranLama),
      fungsiProvider.overrideWithValue(l),
      layananAuthProvider.overrideWithValue(a),
      pengunduhProvider.overrideWithValue(unduhan.panggil),
      ...tambahan,
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
  );
  return HasilPasang(repo: repo, fungsi: f, lama: l, auth: a, unduhan: unduhan, router: router);
}

/// Gulir [teks] sampai terlihat di dalam daftar utama.
Future<void> gulirKe(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
}
