import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/model_sertifikat.dart';
import 'package:portal/data/model.dart' show JenisProgram, StatusPendaftar;
import 'package:portal/layanan/bimbel/fungsi_bimbel.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/hasil_fungsi.dart';

import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fixture_bimbel.dart' show muatFixture;

class _GalatFungsi extends FirebaseFunctionsException {
  _GalatFungsi(String code, String message, {super.details}) : super(code: code, message: message);
}

typedef Contoh = ({String nama, String callable, String? aksi, Map<String, dynamic> data});

List<Contoh> contoh(String arah) => [
  for (final e in (muatFixture('callable')['sah'] as List).cast<Map<String, dynamic>>())
    if (e['arah'] == arah)
      (
        nama: e['nama'] as String,
        callable: e['callable'] as String,
        aksi: arah == 'masukan' ? (e['data'] as Map)['aksi'] as String? : e['aksi'] as String?,
        data: Map<String, dynamic>.from(e['data'] as Map),
      ),
];

String kunci(Contoh c) => kunciFungsi(c.callable, c.aksi);

// Callable lama yang tetap dilayani LayananFungsi (lib/layanan/fungsi.dart), bukan FungsiBimbel.
const callableLama = {'hapusPendaftarProgram', 'hapusAkunSaya'};

List<String> daftarString(Object? v) => [for (final e in v as List) e as String];

/// Panggil metode FungsiBimbel yang sepadan dengan contoh masukan, dengan argumen yang DIBACA dari contoh itu.
final Map<String, Future<Object?> Function(FungsiBimbel f, Map<String, dynamic> d)> dispatcherMasukan = {
  'daftarProgram': (f, d) {
    final berkas = d['berkas'] is Map ? d['berkas'] as Map : const {};
    return f.daftarProgram(
      programId: d['programId'] as String,
      peran: PeranProgram.dariTepat(d['peran'])!,
      data: Map<String, Object?>.from(d['data'] as Map),
      isian: d['isian'] is Map ? Map<String, Object?>.from(d['isian'] as Map) : const {},
      berkas: {
        for (final e in berkas.entries)
          e.key as String: BerkasKirimKabar(nama: e.value['nama'] as String, tipe: e.value['tipe'] as String, bytes: base64Decode(e.value['base64'] as String)),
      },
      hapusBerkas: d['hapusBerkas'] == null ? const [] : daftarString(d['hapusBerkas']),
    );
  },
  'batalDaftarProgram': (f, d) => f.batalDaftarProgram(d['programId'] as String),
  'keluarProgram': (f, d) => f.keluarProgram(d['programId'] as String),
  'hapusProgram': (f, d) =>
      f.hapusProgram(programId: d['programId'] as String, konfirmasi: d['konfirmasi'] as String, hapusUjianIds: d['hapusUjianIds'] == null ? null : daftarString(d['hapusUjianIds'])),
  'kelolaProgram.simpan': (f, d) => f.simpanProgram(
    programId: d['programId'] as String?,
    jenis: d['jenis'] == null ? null : JenisProgram.dari(d['jenis']),
    perubahan: Map<String, Object?>.from(d['perubahan'] as Map),
    diperbaruiMs: d['diperbaruiMs'] as int?,
    konfirmasi: d['konfirmasi'] as String?,
  ),
  'kelolaProgram.salin': (f, d) => f.salinProgram(
    sumberId: d['sumberId'] as String,
    judul: d['judul'] as String,
    mulaiFase1Baru: d['mulaiFase1Baru'] as String,
    salinJadwal: d['salinJadwal'] as bool?,
    uji: d['uji'] as bool?,
  ),
  'kelolaProgram.pratinjauHapus': (f, d) => f.pratinjauHapus(d['programId'] as String),
  'kelolaProgram.buatPertemuan': (f, d) => f.buatPertemuan(d['programId'] as String),
  'kelolaProgram.aturJadwal': (f, d) => f.aturJadwal(d['programId'] as String, [
    for (final p in (d['pertemuan'] as List).cast<Map<Object?, Object?>>())
      ItemJadwal(
        id: p['id']! as String,
        waktu: _waktuJadwal(p),
        judul: p['judul'] as String?,
        dasar: switch (p['dasar']) {
          final Map<Object?, Object?> x => (waktu: _waktuJadwal(x), judul: x['judul'] as String?),
          _ => null,
        },
      ),
  ]),
  'kelolaProgram.kesiapan': (f, d) => f.kesiapan(d['programId'] as String),
  'kelolaProgram.isiDataUji': (f, d) => f.isiDataUji(d['programId'] as String, jumlah: d['jumlah'] as int?),
  'kelolaProgram.turunkanRekaman': (f, d) => f.turunkanRekaman(d['programId'] as String, pertemuanId: d['pertemuanId'] as String?),
  'kelolaPendaftar.putuskan': (f, d) => f.putuskan(d['programId'] as String, [
    for (final k in d['keputusan'] as List)
      KeputusanPendaftar(
        uid: (k as Map)['uid'] as String,
        status: StatusPendaftar.dari(k['status']),
        kelas: k['kelas'] as String?,
        kosongkanKelas: k.containsKey('kelas') && k['kelas'] == null,
        dariStatus: switch (k['dasar']) {
          final Map<Object?, Object?> x => StatusPendaftar.dari(x['status']),
          _ => null,
        },
      ),
  ]),
  'kelolaPendaftar.bagiKelas': (f, d) => f.bagiKelas(d['programId'] as String),
  'kelolaPendaftar.hapus': (f, d) => f.hapusPendaftar(d['programId'] as String, d['uid'] as String),
  'kelolaPendaftar.aturSlot': (f, d) => f.aturSlot(d['programId'] as String, [
    for (final s in (d['slot'] as List).cast<Map<Object?, Object?>>())
      ItemSlot(
        slotId: s['slotId']! as String,
        tentor: _uidSlot(s, 'tentor'),
        fasilitator: _uidSlot(s, 'fasilitator'),
        dasar: switch (s['dasar']) {
          final Map<Object?, Object?> x => (tentor: _uidSlot(x, 'tentor'), fasilitator: _uidSlot(x, 'fasilitator')),
          _ => null,
        },
      ),
  ]),
  'kelolaPresensi.buka': (f, d) => f.bukaAbsen(d['programId'] as String, d['pertemuanId'] as String, rotasi: d['rotasi'] as bool?),
  'kelolaPresensi.tutup': (f, d) => f.tutupAbsen(d['programId'] as String, d['pertemuanId'] as String),
  'kelolaPresensi.bonus': (f, d) => f.beriBonus(d['programId'] as String, d['pertemuanId'] as String, [
    for (final b in d['daftar'] as List) BonusPeserta(uid: (b as Map)['uid'] as String, bonus: b['bonus'] as int),
  ]),
  'kelolaPresensi.manual': (f, d) => f.absenManual(d['programId'] as String, d['pertemuanId'] as String, d['uid'] as String),
  'kelolaPresensi.hapusHadir': (f, d) => f.hapusHadir(d['programId'] as String, d['pertemuanId'] as String, d['uid'] as String),
  'kelolaPresensi.cariPeserta': (f, d) => f.cariPeserta(d['programId'] as String, d['kueri'] as String),
  'kelolaPresensi.koreksi': (f, d) => f.koreksiPoin(
    programId: d['programId'] as String,
    uid: d['uid'] as String,
    delta: d['delta'] as int,
    alasan: d['alasan'] as String,
    idKoreksi: d['idKoreksi'] as String,
  ),
  'kelolaPresensi.resetCoba': (f, d) => f.resetCoba(d['programId'] as String, d['pertemuanId'] as String, uid: d['uid'] as String?),
  'hitungUlangSkor': (f, d) => f.hitungUlangSkor(d['programId'] as String, setelahUid: d['setelahUid'] as String?),
  'kelolaPresensi.bukaSeminar': (f, d) => f.bukaAbsenSeminar(programId: d['programId'] as String, rotasi: d['rotasi'] as bool?),
  'kelolaPresensi.tutupSeminar': (f, d) => f.tutupAbsenSeminar(d['programId'] as String),
  'kelolaPresensi.hadirSeminar': (f, d) => f.hadirSeminar(d['programId'] as String, d['uid'] as String),
  'kelolaPresensi.hapusHadirSeminar': (f, d) => f.hapusHadirSeminar(d['programId'] as String, d['uid'] as String),
  'kelolaPresensi.kampanyeSimpan': (f, d) {
    final s = d['sumber'] as Map<String, dynamic>?;
    return f.simpanKampanye(
      programId: d['programId'] as String,
      idKampanye: d['idKampanye'] as String,
      judul: d['judul'] as String,
      keterangan: d['keterangan'] as String,
      sumber: s == null ? null : (ujianId: s['ujianId'] as String, judulUjian: s['judulUjian'] as String),
      hapusSumber: d.containsKey('sumber') && s == null,
    );
  },
  'kelolaPresensi.hadiahAtur': (f, d) => f.aturHadiah(d['programId'] as String, d['idKampanye'] as String, [
    for (final h in d['daftar'] as List) ItemHadiah(uid: (h as Map)['uid'] as String, poin: h['poin'] as int, catatan: h['catatan'] as String),
  ]),
  'kelolaPresensi.kampanyeBatal': (f, d) => f.batalkanKampanye(d['programId'] as String, d['idKampanye'] as String),
  'kelolaPresensi.geserJadwal': (f, d) => f.geserJadwal(
    programId: d['programId'] as String,
    pertemuanId: d['pertemuanId'] as String,
    mulai: DateTime.fromMillisecondsSinceEpoch(d['mulaiMs'] as int),
    selesai: DateTime.fromMillisecondsSinceEpoch(d['selesaiMs'] as int),
    alasan: d['alasan'] as String,
  ),
  'kodeAbsen': (f, d) => f.kodeAbsen(d['programId'] as String, d['pertemuanId'] as String?),
  'absen': (f, d) => f.absen(programId: d['programId'] as String, pertemuanId: d['pertemuanId'] as String?, token: d['token'] as String?, kode: d['kode'] as String?),
  'kelolaAbstrak.kirim': (f, d) => f.kirimAbstrak(
    programId: d['programId'] as String,
    pertemuanId: d['pertemuanId'] as String,
    teks: d['teks'] as String,
    tautan: d['tautan'] as String?,
  ),
  'kelolaAbstrak.tinjau': (f, d) => f.tinjauAbstrak(
    programId: d['programId'] as String,
    pertemuanId: d['pertemuanId'] as String,
    uid: d['uid'] as String,
    status: StatusAbstrak.dari(d['status']),
    catatan: d['catatan'] as String?,
  ),
  'kelolaBankSoal.salinKeTryout': (f, d) =>
      f.salinKeTryout(ujianId: d['ujianId'] as String, subtesId: d['subtesId'] as String, soalIds: daftarString(d['soalIds'])),
  'ambilFoto': (f, d) => f.ambilFoto(d['programId'] as String, uid: d['uid'] as String?),
  'ambilFoto.jawaban': (f, d) => f.ambilBerkasPendaftaran(d['programId'] as String, d['qid'] as String, uid: d['uid'] as String?),
  'ambilFoto.akun': (f, d) => f.ambilFotoAkun(),
  'ambilFoto.akunAdmin': (f, d) => f.ambilFotoAkunAdmin(daftarString(d['uids'])),
  'ambilFoto.akunSimpan': (f, d) {
    final foto = d['foto'] as Map;
    return f.simpanFotoAkun((bytes: base64Decode(foto['base64'] as String), lebar: 0, tinggi: 0, tipe: foto['tipe'] as String));
  },
  'ambilFoto.laporGagal': (f, d) => f.laporFotoGagal(
    tahap: d['tahap'] as String,
    kode: d['kode'] as String,
    ukuran: d['ukuran'] as int,
    percobaan: d['percobaan'] as int,
    lama: Duration(milliseconds: d['lamaMs'] as int),
    tunda: Duration(milliseconds: d['tundaMs'] as int),
  ),
  'waktuServer': (f, d) => f.waktuServer(),
  'kelolaKabar.simpan': (f, d) {
    final s = d['sasaran'] as Map;
    return f.simpanKabar(
      programId: d['programId'] as String?,
      id: d['id'] as String,
      judul: d['judul'] as String,
      isi: d['isi'] as String,
      jenis: JenisKabar.dari(d['jenis']),
      popup: d['popup'] as bool,
      mulai: DateTime.fromMillisecondsSinceEpoch(d['mulaiMs'] as int),
      sampai: d['sampaiMs'] == null ? null : DateTime.fromMillisecondsSinceEpoch(d['sampaiMs'] as int),
      sasaran: SasaranKabar(peran: daftarString(s['peran']), kelas: daftarString(s['kelas'])),
      formulir: d['formulir'] == null ? null : FormulirKabar.dariMap(d['formulir']),
    );
  },
  'kelolaKabar.penerimaanSimpan': (f, d) => f.simpanPenerimaan(
    programId: d['programId'] as String,
    peran: d['peran'] as String,
    judul: d['judul'] as String,
    isi: d['isi'] as String,
    pertanyaan: [for (final p in d['pertanyaan'] as List) PertanyaanKabar.dariMap(p)],
    labelKonfirmasi: d['labelKonfirmasi'] as String? ?? '',
  ),
  'kelolaKabar.terbit': (f, d) => f.terbitkanKabar(d['programId'] as String?, d['id'] as String),
  'kelolaKabar.tarik': (f, d) => f.tarikKabar(d['programId'] as String?, d['id'] as String),
  'kelolaKabar.hapus': (f, d) => f.hapusKabar(d['programId'] as String?, d['id'] as String),
  'kelolaKabar.hasil': (f, d) => f.hasilKabar(d['programId'] as String, d['id'] as String),
  'kelolaKabar.ambilBerkasJawaban': (f, d) =>
      f.ambilBerkasJawabanKabar(programId: d['programId'] as String, id: d['id'] as String, uid: d['uid'] as String, qid: d['qid'] as String),
  'kelolaKabar.jawab': (f, d) {
    final isian = Map<String, dynamic>.from(d['isian'] as Map);
    final berkas = d['berkas'] is Map ? Map<String, dynamic>.from(d['berkas'] as Map) : const <String, dynamic>{};
    return f.jawabKabar(
      programId: d['programId'] as String,
      id: d['id'] as String,
      teks: {for (final e in isian.entries) if ((e.value as Map).containsKey('teks')) e.key: (e.value as Map)['teks'] as String},
      pilihan: {for (final e in isian.entries) if ((e.value as Map).containsKey('pilihan')) e.key: daftarString((e.value as Map)['pilihan'])},
      berkas: {
        for (final e in berkas.entries)
          e.key: BerkasKirimKabar(
            nama: (e.value as Map)['nama'] as String,
            tipe: (e.value as Map)['tipe'] as String,
            bytes: base64Decode((e.value as Map)['base64'] as String),
          ),
      },
    );
  },
  'kelolaKabar.ambilBerkas': (f, d) => f.ambilBerkasKabar(programId: d['programId'] as String, id: d['id'] as String, qid: d['qid'] as String),
  'kelolaKabar.sertifikatCalon': (f, d) => f.sertifikatCalon(d['programId'] as String),
  'kelolaKabar.sertifikatSiapkan': (f, d) => f.sertifikatSiapkan(
    programId: d['programId'] as String,
    terbit: d['terbit'] as String,
    daftar: [
      for (final b in (d['daftar'] as List).cast<Map<String, dynamic>>())
        IsiSertifikat(
          uid: b['uid'] as String,
          nomor: b['nomor'] as String,
          nama: b['nama'] as String,
          peranLabel: b['peranLabel'] as String,
          keterangan: b['keterangan'] as String,
        ),
    ],
  ),
  'kelolaKabar.sertifikatUbah': (f, d) => f.sertifikatUbah(
    kode: d['kode'] as String,
    isi: IsiSertifikat(nomor: d['nomor'] as String, nama: d['nama'] as String, peranLabel: d['peranLabel'] as String, keterangan: d['keterangan'] as String),
    terbit: d['terbit'] as String,
  ),
  'kelolaKabar.sertifikatTautan': (f, d) => f.sertifikatTautan([
    for (final b in (d['daftar'] as List).cast<Map<String, dynamic>>()) (kode: b['kode'] as String, url: b['url'] as String?),
  ]),
  'kelolaKabar.sertifikatCabut': (f, d) => f.sertifikatCabut(d['kode'] as String, d['alasan'] as String),
  'kelolaKabar.sertifikatDaftar': (f, d) => f.sertifikatDaftar(d['programId'] as String),
  'kelolaKabar.sertifikatBuka': (f, d) => f.sertifikatBuka(d['kode'] as String),
  'kelolaKabar.sertifikatTambahan': (f, d) => f.sertifikatTambahan(
    programId: d['programId'] as String,
    terbit: d['terbit'] as String,
    isi: IsiSertifikat(nomor: d['nomor'] as String, nama: d['nama'] as String, peranLabel: d['peranLabel'] as String, keterangan: d['keterangan'] as String),
    uid: d['uid'] as String?,
    setujuTampil: d['setujuTampil'] as bool,
  ),
  'kelolaKabar.sertifikatSambung': (f, d) => f.sertifikatSambung(d['kode'] as String, d['uid'] as String?),
  'kelolaKabar.sertifikatHapus': (f, d) => f.sertifikatHapus(d['kode'] as String),
};

/// Periksa hasil parse terhadap contoh keluaran [o]; nilai yang diharapkan DIBACA dari contoh itu.
final Map<String, void Function(Object? hasil, Map<String, dynamic> o)> pemeriksaKeluaran = {
  'daftarProgram': (h, o) => expect(h, StatusPendaftar.dari(o['status'])),
  'batalDaftarProgram': (h, o) => expect(h, o['dibatalkan']),
  'keluarProgram': (h, o) => expect(h, o['keluar']),
  'hapusProgram': (h, o) {
    final r = h as HasilHapusProgram;
    expect(r.dihapus, o['dihapus']);
    expect(r.dilepas, o['dilepas']);
    expect(r.anggota, o['anggota']);
  },
  'kelolaProgram.simpan': (h, o) {
    final r = h as HasilSimpanProgram;
    expect(r.programId, o['programId']);
    expect(r.peringatan, o['peringatan']);
    expect(r.perluHitungUlang, o['perluHitungUlang'] ?? false);
  },
  'kelolaProgram.salin': (h, o) => expect(h, o['programId']),
  'kelolaProgram.pratinjauHapus': (h, o) {
    final r = h as HasilPratinjauHapus;
    final hit = o['hitungan'] as Map<String, dynamic>;
    expect(r.hitungan.pendaftar, hit['pendaftar']);
    expect(r.hitungan.keanggotaan, hit['keanggotaan']);
    expect(r.hitungan.foto, hit['foto']);
    expect(r.hitungan.materi, hit['materi']);
    expect(r.hitungan.absen, hit['absen']);
    final tryout = o['tryout'] as List;
    expect(r.tryout, hasLength(tryout.length));
    for (var i = 0; i < tryout.length; i++) {
      expect(r.tryout[i].ujianId, (tryout[i] as Map)['ujianId']);
      expect(r.tryout[i].judul, tryout[i]['judul']);
      expect(r.tryout[i].jumlahSoal, tryout[i]['jumlahSoal']);
    }
    expect(r.jumlahBankSoal, o['jumlahBankSoal']);
    final sertifikat = o['sertifikat'] as Map<String, dynamic>;
    expect(r.jumlahSertifikat, sertifikat['jumlah']);
    expect(r.sertifikatIkutDihapus, sertifikat['ikutDihapus']);
  },
  'kelolaProgram.buatPertemuan': (h, o) {
    final r = h as HasilBuatPertemuan;
    expect(r.dibuat, o['dibuat']);
    expect(r.ada, o['ada']);
    expect(r.dihapus, o['dihapus']);
    expect(r.peringatan, o['peringatan']);
  },
  'kelolaProgram.aturJadwal': (h, o) {
    final r = h as HasilAturJadwal;
    expect(r.diterapkan, o['diterapkan']);
    final p = o['peringatan'] as List;
    expect(r.peringatan, hasLength(p.length));
    for (var i = 0; i < p.length; i++) {
      expect(r.peringatan[i].jenis, (p[i] as Map)['jenis']);
      expect(r.peringatan[i].ids, p[i]['ids']);
      expect(r.peringatan[i].uid, p[i]['uid']);
    }
  },
  'kelolaProgram.kesiapan': (h, o) {
    final r = h as HasilKesiapan;
    expect(r.tahap, o['tahap']);
    for (final (daftar, asli) in [(r.blokir, o['blokir'] as List), (r.peringatan, o['peringatan'] as List)]) {
      expect(daftar, hasLength(asli.length));
      for (var i = 0; i < asli.length; i++) {
        expect(daftar[i].kode, (asli[i] as Map)['kode']);
        expect(daftar[i].pesan, asli[i]['pesan']);
        expect(daftar[i].langkah, asli[i]['langkah']);
      }
    }
  },
  'kelolaProgram.isiDataUji': (h, o) => expect(h, o['dibuat']),
  'kelolaProgram.turunkanRekaman': (h, o) => expect(h, o['diturunkan']),
  'kelolaPendaftar.putuskan': (h, o) {
    final r = h as HasilPutuskan;
    final asli = o['hasil'] as List;
    expect(r.hasil, hasLength(asli.length));
    for (var i = 0; i < asli.length; i++) {
      expect(r.hasil[i].uid, (asli[i] as Map)['uid']);
      expect(r.hasil[i].ok, asli[i]['ok']);
      expect(r.hasil[i].galat, asli[i]['galat']);
      expect(r.hasil[i].peringatan, asli[i]['peringatan']);
    }
    expect(r.gagal.length, asli.where((e) => (e as Map)['ok'] != true).length);
  },
  'kelolaPendaftar.bagiKelas': (h, o) => expect(h, o['dibagi']),
  'kelolaPendaftar.hapus': (h, o) => expect(h, o['dihapus']),
  'kelolaPendaftar.aturSlot': (h, o) {
    final r = h as HasilAturSlot;
    expect(r.diperbarui, o['diperbarui']);
    expect(r.peringatan, o['peringatan']);
  },
  'kelolaPresensi.buka': (h, o) {
    final r = h as HasilBukaAbsen;
    expect(r.absenDibuka, o['absenDibuka']);
    expect(r.absenSampaiMs, o['absenSampaiMs']);
    expect(r.absenSampai!.millisecondsSinceEpoch, o['absenSampaiMs']);
    expect(r.bukaKe, o['bukaKe']);
  },
  'kelolaPresensi.tutup': (h, o) => expect(h, o['ditutup']),
  'kelolaPresensi.bonus': (h, o) => expect(h, o['diperbarui']),
  'kelolaPresensi.manual': (h, o) {
    final r = h as HasilAbsen;
    expect(r.status.nilai, o['status']);
    expect(r.poin, o['poin']);
    expect(r.totalPoin, isNull);
  },
  'kelolaPresensi.hapusHadir': (h, o) => expect(h, o['dihapus']),
  'kelolaPresensi.cariPeserta': (h, o) {
    final r = h as List<PesertaCari>;
    final asli = o['hasil'] as List;
    expect(r, hasLength(asli.length));
    for (var i = 0; i < asli.length; i++) {
      expect(r[i].uid, (asli[i] as Map)['uid']);
      expect(r[i].nama, asli[i]['nama']);
      expect(r[i].kelas, asli[i]['kelas']);
    }
  },
  'kelolaPresensi.koreksi': (h, o) {
    final r = h as HasilKoreksi;
    expect(r.poin, o['poin']);
    expect(r.sudah, o['sudah'] ?? false);
  },
  'kelolaPresensi.resetCoba': (h, o) => expect(h, o['direset']),
  'kelolaPresensi.bukaSeminar': (h, o) {
    final r = h as HasilBukaAbsen;
    expect(r.absenDibuka, o['absenDibuka']);
    expect(r.absenSampaiMs, o['absenSampaiMs']);
    expect(r.absenSampai!.millisecondsSinceEpoch, o['absenSampaiMs']);
    expect(r.bukaKe, o['bukaKe']);
  },
  'kelolaPresensi.tutupSeminar': (h, o) => expect(h, o['ditutup']),
  'kelolaPresensi.hadirSeminar': (h, o) => expect((h as StatusAbsen).nilai, o['status']),
  'kelolaPresensi.hapusHadirSeminar': (h, o) => expect(h, o['dihapus']),
  'kelolaPresensi.kampanyeSimpan': (h, o) => expect(h, o['dibuat']),
  'kelolaPresensi.hadiahAtur': (h, o) {
    final r = h as HasilAturHadiah;
    expect(r.diperbarui, o['diperbarui']);
    final asli = o['dilewati'] as List;
    expect(r.dilewati, hasLength(asli.length));
    for (var i = 0; i < asli.length; i++) {
      expect(r.dilewati[i].uid, (asli[i] as Map)['uid']);
      expect(r.dilewati[i].alasan, asli[i]['alasan']);
    }
  },
  'kelolaPresensi.kampanyeBatal': (h, o) {
    final r = h as HasilBatalKampanye;
    expect(r.ditarik, o['ditarik']);
    expect(r.selesai, o['selesai']);
  },
  'kelolaPresensi.geserJadwal': (h, o) {
    final r = h as HasilGeserJadwal;
    expect(r.mulai?.millisecondsSinceEpoch, o['mulaiMs']);
    expect(r.selesai?.millisecondsSinceEpoch, o['selesaiMs']);
    expect(r.sudahAdaAbsen, o['sudahAdaAbsen']);
    final asli = o['peringatan'] as List;
    expect(r.peringatan, hasLength(asli.length));
    for (var i = 0; i < asli.length; i++) {
      expect(r.peringatan[i].jenis, (asli[i] as Map)['jenis']);
      expect(r.peringatan[i].ids, asli[i]['ids']);
      expect(r.peringatan[i].uid, asli[i]['uid']);
    }
  },
  'hitungUlangSkor': (h, o) {
    final r = h as HasilHitungUlang;
    expect(r.diperiksa, o['diperiksa']);
    expect(r.diperbaiki, o['diperbaiki']);
    expect(r.lanjut, o['lanjut']);
    expect(r.selesai, o['lanjut'] == null);
  },
  'kodeAbsen': (h, o) {
    final r = h as KodeAbsen;
    expect(r.sekarangMs, o['sekarangMs']);
    expect(r.periodeDetik, o['periodeDetik']);
    expect(r.bukaKe, o['bukaKe']);
    expect(r.absenSampaiMs, o['absenSampaiMs']);
    final asli = o['daftar'] as List;
    expect(r.daftar, hasLength(asli.length));
    expect(r.daftar, hasLength(Kontrak.batasKodeBerlakuDepan + 1));
    for (var i = 0; i < asli.length; i++) {
      expect(r.daftar[i].mulaiMs, (asli[i] as Map)['mulaiMs']);
      expect(r.daftar[i].berlakuSampaiMs, asli[i]['berlakuSampaiMs']);
      expect(r.daftar[i].token, asli[i]['token']);
      expect(r.daftar[i].kode, asli[i]['kode']);
    }
  },
  'absen': (h, o) {
    final r = h as HasilAbsen;
    // Keluaran seminar tidak memuat poin, lintas, totalPoin, dan peringkat.
    final seminar = !o.containsKey('poin');
    expect(r.seminar, seminar);
    expect(r.status.nilai, o['status']);
    expect(r.sudahAbsen, o['status'] == 'sudahAbsen');
    expect(r.poin, o['poin'] ?? 0);
    expect(r.lintas, o['lintas'] ?? false);
    expect(r.totalPoin, o['totalPoin']);
    expect(r.peringkat, o['peringkat']);
    expect(r.waktuMs, o['waktuMs']);
    expect(r.sekarangMs, o['sekarangMs']);
  },
  'kelolaAbstrak.kirim': (h, o) => expect((h as StatusAbstrak).nilai, o['status']),
  'kelolaAbstrak.tinjau': (h, o) => expect(h, o['poin']),
  'kelolaBankSoal.salinKeTryout': (h, o) {
    final r = h as HasilSalinKeTryout;
    expect(r.disalin, o['disalin']);
    final asli = o['dilewati'] as List;
    expect(r.dilewati, hasLength(asli.length));
    for (var i = 0; i < asli.length; i++) {
      expect(r.dilewati[i].id, (asli[i] as Map)['id']);
      expect(r.dilewati[i].alasan, asli[i]['alasan']);
    }
  },
  'ambilFoto': (h, o) {
    final r = h as FotoFormal;
    expect(r.tipe, o['tipe']);
    expect(r.base64, o['base64']);
    expect(r.bytes, base64Decode(o['base64'] as String));
  },
  'ambilFoto.akun': (h, o) {
    final r = h as FotoAkun;
    expect(r.ada, o['ada']);
    expect(r.tipe, o['tipe'] ?? '');
    expect(r.base64, o['base64'] ?? '');
    expect(r.bytes, o['ada'] == true ? base64Decode(o['base64'] as String) : isNull);
  },
  'ambilFoto.akunAdmin': (h, o) {
    final r = h as List<FotoAkunAdmin>;
    final foto = (o['foto'] as List).cast<Map>();
    expect(r.map((x) => x.uid), foto.map((x) => x['uid']));
    for (var i = 0; i < r.length; i++) {
      expect(r[i].status, foto[i]['status']);
      expect(r[i].base64, foto[i]['base64'] ?? '');
      expect(r[i].bytes, foto[i]['status'] == 'ada' ? base64Decode(foto[i]['base64'] as String) : isNull);
    }
  },
  'ambilFoto.akunSimpan': (h, o) => expect(h, o['disinkron']),
  'ambilFoto.laporGagal': (h, o) => expect(h, o['dicatat']),
  'ambilFoto.jawaban': (h, o) {
    final r = h as BerkasKabar;
    expect(r.tipe, o['tipe']);
    expect(r.nama, o['nama']);
    expect(r.base64, o['base64']);
  },
  'waktuServer': (h, o) => expect(h, o['sekarangMs']),
  'kelolaKabar.simpan': (h, o) => expect(h, o['dibuat']),
  'kelolaKabar.penerimaanSimpan': (h, o) => expect(h, o['id']),
  'kelolaKabar.terbit': (h, o) => expect((h as StatusKabar).nilai, o['status']),
  'kelolaKabar.tarik': (h, o) => expect((h as StatusKabar).nilai, o['status']),
  'kelolaKabar.hapus': (h, o) => expect(h, o['dihapus']),
  'kelolaKabar.hasil': (h, o) {
    final r = h as HasilKabar;
    expect(r.jumlahJawaban, o['jumlahJawaban']);
    expect(r.terpotong, o['terpotong']);
    final jawaban = o['jawaban'] as List;
    expect(r.jawaban, hasLength(jawaban.length));
    for (var i = 0; i < jawaban.length; i++) {
      final a = jawaban[i] as Map;
      final j = r.jawaban[i];
      expect(j.uid, a['uid']);
      expect(j.nama, a['nama']);
      expect(j.peran, a['peran']);
      expect(j.kelas, a['kelas']);
      expect(j.dikirimMs, a['dikirimMs']);
      expect(j.diperbaruiMs, a['diperbaruiMs']);
      final isian = a['isian'] as Map;
      expect(j.isian.keys.toSet(), isian.keys.toSet());
      for (final e in isian.entries) {
        final x = e.value as Map;
        final y = j.isian[e.key]!;
        if (x.containsKey('teks')) expect(y.teks, x['teks']);
        if (x.containsKey('pilihan')) expect(y.pilihan, x['pilihan']);
        if (x.containsKey('berkas')) {
          final b = x['berkas'] as Map;
          expect(y.berkas!.nama, b['nama']);
          expect(y.berkas!.tipe, b['tipe']);
          expect(y.berkas!.ukuran, b['ukuran']);
          expect(y.berkas!.path, isNull);
        }
      }
    }
    final belum = o['belum'] as List;
    expect(r.belum, hasLength(belum.length));
    for (var i = 0; i < belum.length; i++) {
      final b = belum[i] as Map;
      expect(r.belum[i].uid, b['uid']);
      expect(r.belum[i].nama, b['nama']);
      expect(r.belum[i].peran, b['peran']);
      expect(r.belum[i].kelas, b['kelas']);
    }
  },
  'kelolaKabar.ambilBerkasJawaban': (h, o) {
    final r = h as BerkasKabar;
    expect(r.tipe, o['tipe']);
    expect(r.nama, o['nama']);
    expect(r.bytes, base64Decode(o['base64'] as String));
  },
  'kelolaKabar.jawab': (h, o) {
    final r = h as HasilJawabKabar;
    expect(r.dikirim, o['dikirim']);
    expect(r.diperbaruiMs, o['diperbaruiMs']);
    expect(r.diperbarui!.millisecondsSinceEpoch, o['diperbaruiMs']);
  },
  'kelolaKabar.ambilBerkas': (h, o) {
    final r = h as BerkasKabar;
    expect(r.tipe, o['tipe']);
    expect(r.nama, o['nama']);
    expect(r.bytes, base64Decode(o['base64'] as String));
  },
  'kelolaKabar.sertifikatCalon': (h, o) {
    final r = h as HasilCalonSertifikat;
    expect(r.jenis, o['jenis']);
    expect(r.terpotong, o['terpotong']);
    final calon = (o['calon'] as List).cast<Map<String, dynamic>>();
    expect(r.calon, hasLength(calon.length));
    for (var i = 0; i < calon.length; i++) {
      expect(r.calon[i].uid, calon[i]['uid']);
      expect(r.calon[i].nama, calon[i]['nama']);
      expect(r.calon[i].peran, calon[i]['peran']);
      expect(r.calon[i].kelas, calon[i]['kelas']);
      expect(r.calon[i].hadir, calon[i]['hadir']);
      expect(r.calon[i].layak, calon[i]['layak']);
      expect(r.calon[i].sertifikatKode, calon[i]['sertifikatKode']);
    }
  },
  'kelolaKabar.sertifikatSiapkan': (h, o) {
    final r = h as HasilSiapkanSertifikat;
    expect(r.dibuat, o['dibuat']);
    expect([for (final s in r.sertifikat) {'uid': s.uid, 'kode': s.kode, 'nomor': s.nomor}], o['sertifikat']);
    expect([for (final d in r.dilewati) {'uid': d.id, 'alasan': d.alasan}], o['dilewati']);
  },
  'kelolaKabar.sertifikatUbah': (h, o) => expect(h, o['diubah']),
  'kelolaKabar.sertifikatTautan': (h, o) {
    final r = h as HasilTautanSertifikat;
    expect(r.disimpan, o['disimpan']);
    expect([for (final d in r.dilewati) {'kode': d.id, 'alasan': d.alasan}], o['dilewati']);
  },
  'kelolaKabar.sertifikatCabut': (h, o) => expect(h, o['status']),
  'kelolaKabar.sertifikatDaftar': (h, o) {
    final r = h as HasilDaftarSertifikat;
    expect(r.terpotong, o['terpotong']);
    final daftar = (o['sertifikat'] as List).cast<Map<String, dynamic>>();
    expect(r.sertifikat, hasLength(daftar.length));
    for (var i = 0; i < daftar.length; i++) {
      final s = r.sertifikat[i];
      final e = daftar[i];
      expect(s.kode, e['kode']);
      expect(s.uid, e['uid'] ?? '');
      expect(s.nama, e['nama']);
      expect(s.nomor, e['nomor']);
      expect(s.peran, e['peran'] ?? '');
      expect(s.tambahan, e['tambahan']);
      expect(s.tersambung, e['uid'] != null);
      expect(s.kelas, e['kelas']);
      expect(s.peranLabel, e['peranLabel']);
      expect(s.keterangan, e['keterangan']);
      expect(s.periode, e['periode']);
      expect(s.terbit, e['terbit']);
      expect(s.status.nilai, e['status']);
      expect(s.alasanCabut, e['alasanCabut']);
      expect(s.dicabut?.millisecondsSinceEpoch, e['dicabutMs']);
      expect(s.url, e['url']);
      expect(s.syaratTerpenuhi, e['syaratTerpenuhi']);
      expect(s.dibuat?.millisecondsSinceEpoch, e['dibuatMs']);
    }
  },
  'kelolaKabar.sertifikatBuka': (h, o) => expect(h, o['url']),
  'kelolaKabar.sertifikatTambahan': (h, o) {
    final r = h as ({String kode, String nomor});
    expect(r.kode, o['kode']);
    expect(r.nomor, o['nomor']);
  },
  'kelolaKabar.sertifikatSambung': (h, o) => expect(h, o['diubah']),
  'kelolaKabar.sertifikatHapus': (h, o) => expect(h, o['dihapus']),
};

/// Jam pada satu item `aturJadwal` (atau `dasar`-nya); null bila tidak dikirim.
WaktuJadwal? _waktuJadwal(Map<Object?, Object?> p) {
  DateTime? jam(Object? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms as int);
  return p.containsKey('mulaiMs') ? (mulai: jam(p['mulaiMs']), selesai: jam(p['selesaiMs'])) : null;
}

/// Uid satu peran pada satu slot `aturSlot` (atau `dasar`-nya); null bila tidak dikirim.
List<String>? _uidSlot(Map<Object?, Object?> s, String peran) => s.containsKey(peran) ? daftarString(s[peran]) : null;

/// Argumen sembarang untuk memanggil metode saat yang diuji adalah keluarannya.
final Map<String, Future<Object?> Function(FungsiBimbel f)> dispatcherSembarang = {
  for (final e in dispatcherMasukan.entries)
    e.key: (f) async {
      final contohMasukan = contoh('masukan').firstWhere((c) => kunci(c) == e.key);
      return e.value(f, contohMasukan.data);
    },
};

/// Fungsi palsu LONGGAR (callable yang belum diprogram dijawab peta kosong). Alasan: tes lapisan di berkas ini memanggil
/// metode [FungsiBimbel] satu per satu untuk memeriksa PAYLOAD yang dikirim (nama, aksi, data, batas waktu) atau nilai bawaan
/// parser lunak atas jawaban kosong; jawabannya sendiri bukan yang diuji, dan tidak ada layar yang bisa menyelipkan panggilan
/// tambahan. Tes layar tetap memakai `FakeFungsiBimbel()` yang ketat.
FakeFungsiBimbel _fakeLonggar() => FakeFungsiBimbel(longgar: true);

void main() {
  group('masukan: payload sama persis dengan contoh sah callable.json', () {
    final semua = contoh('masukan');

    test('fixture memuat contoh masukan', () => expect(semua.length, greaterThan(40)));

    test('setiap contoh punya metode yang sepadan (kecuali callable lama)', () {
      final tanpaMetode = [for (final c in semua) if (!callableLama.contains(c.callable) && !dispatcherMasukan.containsKey(kunci(c))) '${c.nama} (${kunci(c)})'];
      expect(tanpaMetode, isEmpty);
    });

    test('callable lama hanya dua dan tidak dilayani FungsiBimbel', () {
      expect({for (final c in semua) if (!dispatcherMasukan.containsKey(kunci(c))) c.callable}, callableLama);
    });

    for (final c in semua.where((c) => dispatcherMasukan.containsKey(kunci(c)))) {
      test('${kunci(c)}: ${c.nama}', () async {
        final fake = _fakeLonggar();
        await dispatcherMasukan[kunci(c)]!(fake, c.data);
        expect(fake.panggilan, hasLength(1));
        final p = fake.panggilan.single;
        expect(p.nama, c.callable);
        expect(p.aksi, c.aksi);
        expect(p.data, equals(c.data), reason: 'payload harus sama persis dengan contoh yang lolos periksaMasukan');
      });
    }
  });

  group('keluaran: contoh sah diparse menjadi tipe hasil dengan nilai benar', () {
    final semua = contoh('keluaran');

    test('fixture memuat contoh keluaran', () => expect(semua.length, greaterThan(30)));

    test('setiap contoh punya pemeriksa dan metode (kecuali callable lama)', () {
      final tanpa = [for (final c in semua) if (!callableLama.contains(c.callable) && !pemeriksaKeluaran.containsKey(kunci(c))) kunci(c)];
      expect(tanpa, isEmpty);
    });

    for (final c in semua.where((c) => pemeriksaKeluaran.containsKey(kunci(c)))) {
      test('${kunci(c)}: ${c.nama}', () async {
        final fake = FakeFungsiBimbel()..atur(c.callable, Map<String, Object?>.from(c.data), aksi: c.aksi);
        final hasil = await dispatcherSembarang[kunci(c)]!(fake);
        pemeriksaKeluaran[kunci(c)]!(hasil, c.data);
      });
    }
  });

  group('parser lunak: bidang hilang tidak melempar', () {
    test('peta kosong dan tipe salah menjadi nilai bawaan', () async {
      for (final jawaban in <Map<String, Object?>>[
        {},
        {'programId': 5, 'peringatan': 'bukan larik', 'hasil': 3, 'daftar': 'x', 'hitungan': 'x', 'dilewati': 1},
      ]) {
        final fake = FakeFungsiBimbel();
        for (final k in dispatcherMasukan.keys) {
          if (k == 'waktuServer') continue; // jam rusak sengaja dilempar sebagai galat (diuji terpisah)
          final bagian = k.split('.');
          fake.atur(bagian.first, jawaban, aksi: bagian.length > 1 ? bagian.last : null);
        }
        for (final e in dispatcherSembarang.entries) {
          if (e.key == 'waktuServer') continue;
          await e.value(fake);
        }
      }
    });

    test('nilai bawaan masuk akal', () async {
      final f = _fakeLonggar();
      expect((await f.simpanProgram(perubahan: {'judul': 'x'})).perluHitungUlang, isFalse);
      expect((await f.kesiapan('p')).blokir, isEmpty);
      expect((await f.buatPertemuan('p')).dihapus, 0, reason: 'server lama tidak mengirim `dihapus`');
      expect((await f.absen(programId: 'p', pertemuanId: 'A_pu_1', kode: '123456')).status, StatusAbsen.sudahAbsen);
      expect(await f.daftarProgram(programId: 'p', peran: PeranProgram.peserta, data: {}), StatusPendaftar.menunggu);
      expect((await f.hitungUlangSkor('p')).selesai, isTrue);
      expect((await f.ambilFoto('p')).bytes, isNull);
      expect((await f.putuskan('p', [const KeputusanPendaftar.tolak('u')])).hasil, isEmpty);
    });

    test('base64 rusak menjadi null, bukan melempar', () {
      expect(const FotoFormal(tipe: 'image/png', base64: '***bukan base64***').bytes, isNull);
    });
  });

  group('nama callable dan aksi hanya dari Kontrak', () {
    test('setiap aksi di Kontrak punya satu metode (jejak panggilan)', () async {
      final dipakai = <String>{};
      for (final c in contoh('masukan')) {
        if (callableLama.contains(c.callable)) continue;
        final fake = _fakeLonggar();
        await dispatcherMasukan[kunci(c)]!(fake, c.data);
        dipakai.add(kunci(c));
      }
      final harapan = <String>{
        Kontrak.callableDaftarProgram,
        Kontrak.callableBatalDaftarProgram,
        Kontrak.callableKeluarProgram,
        Kontrak.callableHapusProgram,
        Kontrak.callableHitungUlangSkor,
        Kontrak.callableKodeAbsen,
        Kontrak.callableAbsen,
        Kontrak.callableAmbilFoto,
        Kontrak.callableWaktuServer,
        for (final a in Kontrak.daftarAksiKelolaProgram) '${Kontrak.callableKelolaProgram}.$a',
        for (final a in Kontrak.daftarAksiKelolaPendaftar) '${Kontrak.callableKelolaPendaftar}.$a',
        for (final a in Kontrak.daftarAksiKelolaPresensi) '${Kontrak.callableKelolaPresensi}.$a',
        for (final a in Kontrak.daftarAksiKelolaAbstrak) '${Kontrak.callableKelolaAbstrak}.$a',
        for (final a in Kontrak.daftarAksiKelolaBankSoal) '${Kontrak.callableKelolaBankSoal}.$a',
        for (final a in Kontrak.daftarAksiKelolaKabar) '${Kontrak.callableKelolaKabar}.$a',
        for (final a in Kontrak.daftarAksiAmbilFoto) '${Kontrak.callableAmbilFoto}.$a',
      };
      expect(dipakai, harapan, reason: 'tiap callable dan aksi kontrak harus punya metode dan contoh masukan');
    });

    test('tidak ada panggilan yang mengirim jam klien', () async {
      final fake = _fakeLonggar();
      for (final c in contoh('masukan')) {
        if (callableLama.contains(c.callable)) continue;
        await dispatcherMasukan[kunci(c)]!(fake, c.data);
      }
      for (final p in fake.panggilan) {
        for (final k in ['sekarang', 'waktuMs', 'waktu', 'jam', 'sekarangMs']) {
          expect(p.data.containsKey(k), isFalse, reason: '${p.kunci} mengirim $k');
        }
      }
    });
  });

  group('batas waktu per panggilan', () {
    test('sesuai kontrak', () async {
      final fake = _fakeLonggar();
      for (final c in contoh('masukan')) {
        if (callableLama.contains(c.callable)) continue;
        await dispatcherMasukan[kunci(c)]!(fake, c.data);
      }
      final batas = {for (final p in fake.panggilan) p.nama: p.batas};
      expect(batas[Kontrak.callableAbsen], const Duration(seconds: 20));
      expect(batas[Kontrak.callableKodeAbsen], const Duration(seconds: 15));
      expect(batas[Kontrak.callableWaktuServer], const Duration(seconds: 10));
      expect(batas[Kontrak.callableHapusProgram], const Duration(seconds: 540));
      for (final n in [
        Kontrak.callableDaftarProgram,
        Kontrak.callableBatalDaftarProgram,
        Kontrak.callableKeluarProgram,
        Kontrak.callableKelolaPresensi,
        Kontrak.callableHitungUlangSkor,
        Kontrak.callableKelolaAbstrak,
        Kontrak.callableKelolaBankSoal,
        Kontrak.callableAmbilFoto,
        Kontrak.callableKelolaKabar,
      ]) {
        final b = batas[n]!;
        expect(b >= const Duration(seconds: 60) && b <= const Duration(seconds: 120), isTrue, reason: '$n: $b');
      }
    });

    test('kelolaProgram dan kelolaPendaftar: 60 detik untuk aksi singkat yang aman diulang, 300 untuk yang lain', () async {
      final fake = _fakeLonggar();
      for (final c in contoh('masukan')) {
        if (callableLama.contains(c.callable)) continue;
        await dispatcherMasukan[kunci(c)]!(fake, c.data);
      }
      final singkat = {
        for (final p in fake.panggilan)
          if ((p.nama == Kontrak.callableKelolaProgram || p.nama == Kontrak.callableKelolaPendaftar) && p.batas == const Duration(seconds: 60)) p.aksi,
      };
      final lama = {
        for (final p in fake.panggilan)
          if ((p.nama == Kontrak.callableKelolaProgram || p.nama == Kontrak.callableKelolaPendaftar) && p.batas == const Duration(seconds: 300)) p.aksi,
      };
      expect(singkat, {
        Kontrak.aksiKelolaProgramSimpan,
        Kontrak.aksiKelolaProgramAturJadwal,
        Kontrak.aksiKelolaProgramPratinjauHapus,
        Kontrak.aksiKelolaProgramKesiapan,
        Kontrak.aksiKelolaPendaftarAturSlot,
        Kontrak.aksiKelolaPendaftarHapus,
        Kontrak.aksiKelolaPendaftarPutuskan,
      });
      expect(lama, {
        Kontrak.aksiKelolaProgramSalin,
        Kontrak.aksiKelolaProgramBuatPertemuan,
        Kontrak.aksiKelolaProgramIsiDataUji,
        Kontrak.aksiKelolaProgramTurunkanRekaman,
        Kontrak.aksiKelolaPendaftarBagiKelas,
      });
    });

    test('putuskan: sampai 10 orang 60 detik, lebih dari itu 300', () async {
      final fake = _fakeLonggar();
      for (final (jumlah, detik) in [(1, 60), (10, 60), (11, 300), (300, 300)]) {
        await fake.putuskan('p', [for (var i = 0; i < jumlah; i++) KeputusanPendaftar.terima('uid-$i')]);
        expect(fake.terakhir!.batas, Duration(seconds: detik), reason: '$jumlah orang');
      }
    });
  });

  group('galat dibungkus GalatBimbel', () {
    test('FirebaseFunctionsException menjadi GalatBimbel Indonesia', () async {
      final fake = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, _GalatFungsi('aborted', 'ABORTED'), aksi: Kontrak.aksiKelolaProgramSimpan);
      await expectLater(
        fake.simpanProgram(perubahan: {'judul': 'x'}),
        throwsA(isA<GalatBimbel>().having((g) => g.pesan, 'pesan', 'Server sedang sibuk. Coba lagi.').having((g) => g.kode, 'kode', 'aborted')),
      );
    });

    test('pesan server Indonesia dipertahankan', () async {
      final fake = FakeFungsiBimbel()..aturGalat(Kontrak.callableDaftarProgram, _GalatFungsi('failed-precondition', 'Kuota pendaftaran sudah penuh.'));
      await expectLater(
        fake.daftarProgram(programId: 'p', peran: PeranProgram.peserta, data: {}),
        throwsA(isA<GalatBimbel>().having((g) => g.pesan, 'pesan', 'Kuota pendaftaran sudah penuh.')),
      );
    });

    test('galat absen membawa alasan', () async {
      final fake = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAbsen, _GalatFungsi('failed-precondition', 'Kode tidak valid atau sudah kedaluwarsa.', details: {'alasan': 'kodeTidakValid'}));
      await expectLater(
        fake.absen(programId: 'p', pertemuanId: 'A_pu_1', kode: '123456'),
        throwsA(isA<GalatBimbel>().having((g) => g.alasan, 'alasan', AlasanAbsen.kodeTidakValid)),
      );
    });

    test('galat apa pun (bukan Firebase) tetap GalatBimbel', () async {
      final fake = FakeFungsiBimbel()..aturGalat(Kontrak.callableWaktuServer, StateError('jaringan putus'));
      await expectLater(fake.waktuServer(), throwsA(isA<GalatBimbel>().having((g) => g.pesan, 'pesan', GalatBimbel.pesanUmum)));
    });

    test('setiap metode membungkus galat', () async {
      for (final c in contoh('masukan')) {
        if (callableLama.contains(c.callable)) continue;
        final fake = FakeFungsiBimbel()..aturGalat(c.callable, _GalatFungsi('unavailable', 'UNAVAILABLE'), aksi: c.aksi);
        await expectLater(dispatcherMasukan[kunci(c)]!(fake, c.data), throwsA(isA<GalatBimbel>()), reason: kunci(c));
      }
    });

    test('waktuServer tanpa angka dilempar sebagai galat', () async {
      final fake = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 'besok'});
      await expectLater(fake.waktuServer(), throwsA(isA<GalatBimbel>()));
    });
  });

  group('masukan khusus', () {
    test('absen wajib tepat satu dari token dan kode', () async {
      final fake = FakeFungsiBimbel();
      await expectLater(fake.absen(programId: 'p', pertemuanId: 'A_pu_1'), throwsA(isA<GalatBimbel>()));
      await expectLater(fake.absen(programId: 'p', pertemuanId: 'A_pu_1', token: 'abcdefghijklmnop', kode: '123456'), throwsA(isA<GalatBimbel>()));
      expect(fake.panggilan, isEmpty, reason: 'tidak boleh menelepon server dengan masukan salah');
    });

    test('kode dikirim apa adanya (server yang membuang spasi)', () async {
      final fake = _fakeLonggar();
      await fake.absen(programId: 'p', pertemuanId: 'A_pu_1', kode: '123 456');
      expect(fake.terakhir!.data['kode'], '123 456');
      expect(fake.terakhir!.data.containsKey('token'), isFalse);
    });

    test('absen dan kodeAbsen seminar tidak mengirim kunci pertemuanId (bukan null)', () async {
      final fake = _fakeLonggar();
      await fake.absen(programId: 'seminar-1', token: 'abcdefghijklmnop');
      expect(fake.terakhir!.data, {'programId': 'seminar-1', 'token': 'abcdefghijklmnop'});
      await fake.absen(programId: 'seminar-1', kode: '123456');
      expect(fake.terakhir!.data, {'programId': 'seminar-1', 'kode': '123456'});
      await fake.kodeAbsen('seminar-1', null);
      expect(fake.terakhir!.nama, Kontrak.callableKodeAbsen);
      expect(fake.terakhir!.data, {'programId': 'seminar-1'});
      for (final p in fake.panggilan) {
        expect(p.data.containsKey('pertemuanId'), isFalse, reason: p.kunci);
      }
    });

    test('absen seminar tetap wajib tepat satu dari token dan kode', () async {
      final fake = FakeFungsiBimbel();
      await expectLater(fake.absen(programId: 'seminar-1'), throwsA(isA<GalatBimbel>()));
      expect(fake.panggilan, isEmpty);
    });

    test('bukaAbsenSeminar tanpa rotasi tidak mengirim kunci rotasi', () async {
      final fake = _fakeLonggar();
      await fake.bukaAbsenSeminar(programId: 'seminar-1');
      expect(fake.terakhir!.aksi, Kontrak.aksiKelolaPresensiBukaSeminar);
      expect(fake.terakhir!.data, {'aksi': Kontrak.aksiKelolaPresensiBukaSeminar, 'programId': 'seminar-1'});
    });

    test('hadirSeminar: status tidak dikenal dibaca sudahAbsen; hapusHadirSeminar tanpa jawaban dibaca false', () async {
      final fake = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaPresensi, {'status': 'aneh'}, aksi: Kontrak.aksiKelolaPresensiHadirSeminar)
        ..atur(Kontrak.callableKelolaPresensi, {}, aksi: Kontrak.aksiKelolaPresensiHapusHadirSeminar)
        ..atur(Kontrak.callableKelolaPresensi, {}, aksi: Kontrak.aksiKelolaPresensiTutupSeminar);
      expect(await fake.hadirSeminar('seminar-1', 'uid-peserta-4'), StatusAbsen.sudahAbsen);
      expect(await fake.hapusHadirSeminar('seminar-1', 'uid-peserta-4'), isFalse);
      expect(await fake.tutupAbsenSeminar('seminar-1'), isFalse);
    });

    test('simpanProgram menolak kunci yang bukan kunci perubahan', () async {
      final fake = FakeFungsiBimbel();
      await expectLater(fake.simpanProgram(programId: 'p', perubahan: {'jumlahPendaftar': 0}), throwsA(isA<GalatBimbel>()));
      await expectLater(fake.simpanProgram(programId: 'p', perubahan: {'pertemuanDibuat': true}), throwsA(isA<GalatBimbel>()));
      expect(fake.panggilan, isEmpty);
    });

    test('simpanProgram menerima semua kunci dari ProgramBimbel.keMap', () async {
      final fake = _fakeLonggar();
      final program = ProgramBimbel(id: 'p', judul: 'Judul', kelas: const ['A'], mapel: Mapel.bawaan);
      await fake.simpanProgram(programId: 'p', perubahan: program.keMap(), diperbaruiMs: 1);
      expect(fake.terakhir!.data['perubahan'], program.keMap());
      expect(program.keMap().keys.toSet(), Kontrak.daftarKunciPerubahanProgram.toSet());
    });

    test('tinjauAbstrak menolak status diajukan', () async {
      final fake = FakeFungsiBimbel();
      await expectLater(
        fake.tinjauAbstrak(programId: 'p', pertemuanId: 'A_pu_1', uid: 'u', status: StatusAbstrak.diajukan),
        throwsA(isA<GalatBimbel>()),
      );
      expect(fake.panggilan, isEmpty);
    });

    test('daftarProgram tidak mengirim data akun atau foto; isian dan berkas hanya bila ada', () async {
      final fake = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      expect(await fake.daftarProgram(programId: 'p', peran: PeranProgram.fasilitator, data: {'setuju': {}}), StatusPendaftar.diterima);
      expect(fake.terakhir!.data, {'programId': 'p', 'peran': 'fasilitator', 'data': {'setuju': {}}});

      final bytes = Uint8List.fromList([37, 80, 68, 70]);
      await fake.daftarProgram(
        programId: 'p',
        peran: PeranProgram.peserta,
        data: {},
        isian: {'q1': {'teks': 'x'}},
        berkas: {'q2': BerkasKirimKabar(nama: 'rapor.pdf', tipe: 'application/pdf', bytes: bytes)},
      );
      expect(fake.terakhir!.data['isian'], {'q1': {'teks': 'x'}});
      expect(fake.terakhir!.data['berkas'], {
        'q2': {'tipe': 'application/pdf', 'base64': base64Encode(bytes), 'nama': 'rapor.pdf'},
      });
    });

    test('daftarProgram menunggu sampai 120 detik', () async {
      final fake = _fakeLonggar();
      await fake.daftarProgram(programId: 'p', peran: PeranProgram.peserta, data: {});
      expect(fake.terakhir!.batas, const Duration(seconds: 120));
    });

    test('Foto Profil: lihat dan unggah memakai aksi kontrak', () async {
      final fake = FakeFungsiBimbel()
        ..atur(Kontrak.callableAmbilFoto, {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun)
        ..atur(Kontrak.callableAmbilFoto, {'disinkron': 2}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      final lihat = await fake.ambilFotoAkun();
      expect(lihat.ada, isFalse);
      expect(lihat.bytes, isNull);
      expect(fake.terakhir!.data, {'aksi': Kontrak.aksiAmbilFotoAkun});

      final bytes = Uint8List.fromList([1, 2, 3]);
      expect(await fake.simpanFotoAkun((bytes: bytes, lebar: 1, tinggi: 1, tipe: 'image/jpeg')), 2);
      expect(fake.terakhir!.data, {
        'aksi': Kontrak.aksiAmbilFotoAkunSimpan,
        'foto': {'tipe': 'image/jpeg', 'base64': base64Encode(bytes)},
      });
      expect(FotoAkun.dariMap({'ada': true, 'base64': '***'}).bytes, isNull);
    });

    test('KeputusanPendaftar: kelas hanya dikirim bila ada atau dikosongkan eksplisit', () {
      expect(const KeputusanPendaftar.terima('u', kelas: 'A').keMap(), {'uid': 'u', 'status': 'diterima', 'kelas': 'A'});
      expect(const KeputusanPendaftar.terima('u').keMap(), {'uid': 'u', 'status': 'diterima'});
      expect(const KeputusanPendaftar.tolak('u').keMap(), {'uid': 'u', 'status': 'ditolak'});
      expect(const KeputusanPendaftar.menunggu('u').keMap(), {'uid': 'u', 'status': 'menunggu', 'kelas': null});
    });

    test('KeputusanPendaftar: status yang dilihat admin dikirim sebagai dasar (A-212)', () {
      expect(const KeputusanPendaftar.terima('u', kelas: 'A', dariStatus: StatusPendaftar.diterima).keMap(), {
        'uid': 'u',
        'status': 'diterima',
        'kelas': 'A',
        'dasar': {'status': 'diterima'},
      });
      expect(const KeputusanPendaftar.tolak('u', dariStatus: StatusPendaftar.menunggu).keMap(), {
        'uid': 'u',
        'status': 'ditolak',
        'dasar': {'status': 'menunggu'},
      });
      expect(const KeputusanPendaftar.menunggu('u', dariStatus: StatusPendaftar.ditolak).keMap(), {
        'uid': 'u',
        'status': 'menunggu',
        'kelas': null,
        'dasar': {'status': 'ditolak'},
      });
      expect(const KeputusanPendaftar(uid: 'u', status: StatusPendaftar.diterima, dariStatus: StatusPendaftar.menunggu).keMap(), {
        'uid': 'u',
        'status': 'diterima',
        'dasar': {'status': 'menunggu'},
      });
    });

    test('ItemJadwal mengirim hanya kolom yang diisi, memakai milidetik, dan mengosongkan jadwal dengan null', () {
      const kosong = (mulai: null, selesai: null);
      final penuh = (mulai: DateTime.fromMillisecondsSinceEpoch(1803862800000), selesai: DateTime.fromMillisecondsSinceEpoch(1803870000000));
      expect(const ItemJadwal(id: 'A_pu_1', waktu: kosong).keMap(), {'id': 'A_pu_1', 'mulaiMs': null, 'selesaiMs': null});
      expect(ItemJadwal(id: 'A_pu_1', waktu: penuh, judul: 'J').keMap(), {'id': 'A_pu_1', 'mulaiMs': 1803862800000, 'selesaiMs': 1803870000000, 'judul': 'J'});
      expect(ItemJadwal(id: 'A_pu_1', waktu: penuh, dasar: (waktu: kosong, judul: null)).keMap(), {
        'id': 'A_pu_1',
        'mulaiMs': 1803862800000,
        'selesaiMs': 1803870000000,
        'dasar': {'mulaiMs': null, 'selesaiMs': null},
      });
      expect(const ItemJadwal(id: 'A_pu_1', judul: 'J', dasar: (waktu: null, judul: '')).keMap(), {
        'id': 'A_pu_1',
        'judul': 'J',
        'dasar': {'judul': ''},
      });
    });
  });

  group('hitungUlangSkorSemua', () {
    test('mengulang sampai lanjut null dan menjumlahkan', () async {
      final fake = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableHitungUlangSkor, (d) {
          return switch (d['setelahUid']) {
            null => {'diperiksa': 40, 'diperbaiki': 2, 'lanjut': 'uid-40'},
            'uid-40' => {'diperiksa': 40, 'diperbaiki': 1, 'lanjut': 'uid-80'},
            _ => {'diperiksa': 10, 'diperbaiki': 0, 'lanjut': null},
          };
        });
      final halaman = <int>[];
      final h = await fake.hitungUlangSkorSemua('p', saatHalaman: (x) => halaman.add(x.diperiksa));
      expect(h.diperiksa, 90);
      expect(h.diperbaiki, 3);
      expect(h.selesai, isTrue);
      expect(halaman, [40, 40, 10]);
      expect(fake.panggilan.map((p) => p.data['setelahUid']), [null, 'uid-40', 'uid-80']);
    });

    test('kursor yang berulang menghentikan putaran tanpa akhir', () async {
      final fake = FakeFungsiBimbel()..atur(Kontrak.callableHitungUlangSkor, {'diperiksa': 1, 'diperbaiki': 0, 'lanjut': 'sama'});
      final h = await fake.hitungUlangSkorSemua('p');
      expect(fake.panggilan.length, lessThan(5));
      expect(h.diperiksa, fake.panggilan.length);
    });

    test('galat di tengah menghentikan dengan GalatBimbel', () async {
      var n = 0;
      final fake = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableHitungUlangSkor, (d) {
          if (++n == 2) throw _GalatFungsi('aborted', 'ABORTED');
          return {'diperiksa': 40, 'diperbaiki': 0, 'lanjut': 'uid-$n'};
        });
      await expectLater(fake.hitungUlangSkorSemua('p'), throwsA(isA<GalatBimbel>()));
    });
  });

  group('FakeFungsiBimbel', () {
    test('mencatat panggilan, aksi, dan batas; panggilanUntuk menyaring', () async {
      final fake = _fakeLonggar();
      await fake.bagiKelas('p');
      await fake.buatPertemuan('p');
      await fake.waktuServer().catchError((_) => 0);
      expect(fake.panggilanUntuk(Kontrak.callableKelolaPendaftar), hasLength(1));
      expect(fake.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramBuatPertemuan), hasLength(1));
      expect(fake.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan), isEmpty);
      expect(fake.terakhir!.nama, Kontrak.callableWaktuServer);
      fake.bersihkan();
      expect(fake.panggilan, isEmpty);
    });

    test('mode ketat melempar pada panggilan yang belum diprogram', () async {
      final fake = FakeFungsiBimbel();
      await expectLater(fake.bagiKelas('p'), throwsA(isA<GalatBimbel>()));
      // Catatan panggilan tak diprogram berisi kuncinya; mengambilnya berarti mengakui (tanpa itu tes gagal saat selesai).
      expect(fake.ambilTakDiprogram(), ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarBagiKelas}']);
      expect(fake.ambilTakDiprogram(), isEmpty);
      expect(fake.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarBagiKelas}']);
    });

    test('bawaan ketat: pemanggil mentah melempar StateError yang menyebut callable dan aksi', () async {
      final fake = FakeFungsiBimbel();
      await expectLater(
        fake.pemanggil(Kontrak.callableKelolaPresensi, {'aksi': Kontrak.aksiKelolaPresensiTutup, 'programId': 'p'}),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'pesan',
            allOf(contains('callable "${Kontrak.callableKelolaPresensi}"'), contains('aksi "${Kontrak.aksiKelolaPresensiTutup}"'), contains('belum diprogram')),
          ),
        ),
      );
      await expectLater(
        fake.pemanggil(Kontrak.callableKeluarProgram, {'programId': 'p'}),
        throwsA(isA<StateError>().having((e) => e.message, 'pesan', allOf(contains('callable "${Kontrak.callableKeluarProgram}"'), contains('aksi tidak ada')))),
      );
      expect(fake.ambilTakDiprogram(), ['${Kontrak.callableKelolaPresensi}.${Kontrak.aksiKelolaPresensiTutup}', Kontrak.callableKeluarProgram]);
    });

    test('program satu aksi tidak menjawab aksi lain dari callable yang sama', () async {
      final fake = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPendaftar, {'ditempatkan': 3}, aksi: Kontrak.aksiKelolaPendaftarBagiKelas);
      await fake.bagiKelas('p');
      await expectLater(fake.hapusPendaftar('p', 'u'), throwsA(isA<GalatBimbel>()));
      expect(fake.ambilTakDiprogram(), ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarHapus}']);
    });

    test('longgar: panggilan yang belum diprogram dijawab peta kosong dan tidak dicatat sebagai pelanggaran', () async {
      // Longgar disengaja: inilah perilaku opsi longgar yang diuji.
      final fake = FakeFungsiBimbel(longgar: true);
      expect(await fake.pemanggil(Kontrak.callableKeluarProgram, {'programId': 'p'}), isEmpty);
      expect(fake.ambilTakDiprogram(), isEmpty);
      expect(fake.kunciPanggilan, [Kontrak.callableKeluarProgram]);
    });

    test('tahan menunda jawaban sampai diselesaikan', () async {
      final fake = FakeFungsiBimbel();
      final c = fake.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarBagiKelas);
      var selesai = false;
      final f = fake.bagiKelas('p').then((n) {
        selesai = true;
        return n;
      });
      await Future<void>.delayed(Duration.zero);
      expect(selesai, isFalse);
      c.complete({'dibagi': 7});
      expect(await f, 7);
    });
  });
}
