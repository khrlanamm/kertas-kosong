import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/lapor_foto.dart';
import 'package:portal/util/bimbel/draf_form.dart';

import 'bantu/fake_fungsi_bimbel.dart';

// Laporan unggah foto yang gagal (A-187): antre di browser saat jaringan putus, dikirim saat portal dibuka lagi, dibatasi
// jumlahnya, dan hilang saat keluar akun.

const _putus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
const _kunci = '${awalanKunciLaporFoto}u1';

class _PenyimpanTertutup extends PenyimpanDraf {
  const _PenyimpanTertutup();
  @override
  String? baca(String kunci) => null;
  @override
  void tulis(String kunci, String nilai) => throw StateError('diblokir');
  @override
  void hapus(String kunci) {}
  @override
  void hapusBerawalan(String awalan) {}
  @override
  List<String> kunciBerawalan(String awalan) => const [];
}

void main() {
  late FakeFungsiBimbel fungsi;
  late PenyimpanDrafMemori simpan;
  late DateTime kini;
  String? uid;

  PelaporFoto pelapor([PenyimpanDraf? p]) => PelaporFoto(fungsi: fungsi, penyimpan: p ?? simpan, uid: () => uid, sekarang: () => kini);
  List<Map<String, Object?>> terkirim() => [for (final p in fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoLaporGagal)) p.data];
  void berhasil() => fungsi.atur(Kontrak.callableAmbilFoto, {'dicatat': true}, aksi: Kontrak.aksiAmbilFotoLaporGagal);
  void putus() => fungsi.aturGalat(Kontrak.callableAmbilFoto, _putus, aksi: Kontrak.aksiAmbilFotoLaporGagal);

  setUp(() {
    fungsi = FakeFungsiBimbel();
    simpan = PenyimpanDrafMemori();
    kini = DateTime.utc(2026, 12, 24, 5);
    uid = 'u1';
    berhasil();
  });

  test('terkirim langsung dan antrean kosong lagi; kode asing dan angka berlebih dirapikan', () async {
    pelapor().catat(tahap: Kontrak.tahapFotoKirim, kode: 'Bukan Kode!', ukuran: -5, percobaan: 99, lama: const Duration(hours: 2));
    await pumpEventQueue();
    expect(terkirim().single, {
      'aksi': 'laporGagal',
      'tahap': 'kirim',
      'kode': 'lain',
      'ukuran': 0,
      'percobaan': Kontrak.batasLaporFotoPercobaanMaks,
      'lamaMs': Kontrak.batasLaporFotoLamaMaksMs,
      'tundaMs': 0,
    });
    expect(simpan.isi, isEmpty);
  });

  test('jaringan putus: antre (paling banyak 5 terbaru), lalu dikirim oleh sesi berikutnya dengan jedanya', () async {
    putus();
    final p = pelapor();
    for (var i = 1; i <= 7; i++) {
      p.catat(tahap: Kontrak.tahapFotoKirim, kode: 'unavailable', ukuran: i);
      await pumpEventQueue();
    }
    expect((jsonDecode(simpan.isi[_kunci]!) as List).map((x) => (x as Map)['ukuran']), [3, 4, 5, 6, 7]);

    fungsi.bersihkan();
    berhasil();
    kini = kini.add(const Duration(minutes: 10));
    await pelapor().kirimTertunda();
    expect(terkirim().map((d) => d['ukuran']), [3, 4, 5, 6, 7]);
    expect(terkirim().map((d) => d['tundaMs']).toSet(), {600000});
    expect(simpan.isi, isEmpty);
  });

  test('ditolak server: laporan dibuang, tidak diulang selamanya', () async {
    fungsi.aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'invalid-argument', pesan: 'Aksi tidak dikenal.'), aksi: Kontrak.aksiAmbilFotoLaporGagal);
    pelapor().catat(tahap: Kontrak.tahapFotoPilih, kode: 'format');
    await pumpEventQueue();
    expect(terkirim(), hasLength(1));
    expect(simpan.isi, isEmpty);
  });

  test('paling banyak ${PelaporFoto.maksPerSesi} laporan per sesi; tanpa akun tidak melapor', () async {
    final p = pelapor();
    for (var i = 0; i < 15; i++) {
      p.catat(tahap: Kontrak.tahapFotoPilih, kode: 'format');
      await pumpEventQueue();
    }
    expect(terkirim(), hasLength(PelaporFoto.maksPerSesi));
    uid = null;
    pelapor().catat(tahap: Kontrak.tahapFotoPilih, kode: 'format');
    await pumpEventQueue();
    expect(terkirim(), hasLength(PelaporFoto.maksPerSesi));
  });

  test('antrean akun lain tidak dikirim; keluar akun menghapus semua antrean', () async {
    putus();
    pelapor().catat(tahap: Kontrak.tahapFotoKirim, kode: 'unavailable');
    await pumpEventQueue();
    fungsi.bersihkan();
    berhasil();
    uid = 'u2';
    await pelapor().kirimTertunda();
    expect(terkirim(), isEmpty);
    expect(simpan.isi, contains(_kunci));
    hapusSemuaDrafForm(simpan);
    expect(simpan.isi, isEmpty);
  });

  test('keluar akun saat laporan sedang dikirim: antrean tidak hidup lagi', () async {
    final tahan = fungsi.tahan(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoLaporGagal);
    pelapor().catat(tahap: Kontrak.tahapFotoKirim, kode: 'unavailable');
    await pumpEventQueue();
    hapusSemuaDrafForm(simpan);
    tahan.complete({'dicatat': true});
    await pumpEventQueue();
    expect(simpan.isi, isEmpty);
  });

  test('penyimpanan browser diblokir: dicoba sekali langsung; isi rusak dibaca kosong', () async {
    pelapor(const _PenyimpanTertutup()).catat(tahap: Kontrak.tahapFotoPotong, kode: 'gagal-olah');
    await pumpEventQueue();
    expect(terkirim(), hasLength(1));
    simpan.isi[_kunci] = '{rusak';
    await pelapor().kirimTertunda();
    expect(terkirim(), hasLength(1));
  });
}
