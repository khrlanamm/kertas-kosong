import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram, Pengguna, StatusPendaftar, TipeSoal;

// ---------------------------------------------------------------------------------------------------------------------
// Fixture bersama dengan tes TypeScript: functions/test/fixtures/bimbel/*.json (dijalankan dari apps/portal).
// ---------------------------------------------------------------------------------------------------------------------

/// Ubah penanda waktu `{"_t": "<ISO>"}` menjadi `Timestamp` secara rekursif.
Object? hidrasi(Object? v) {
  if (v is Map) {
    if (v.length == 1 && v['_t'] is String) return Timestamp.fromDate(DateTime.parse(v['_t'] as String));
    return {for (final e in v.entries) e.key as String: hidrasi(e.value)};
  }
  if (v is List) return [for (final e in v) hidrasi(e)];
  return v;
}

Object? muatJson(String nama) => jsonDecode(File('../../functions/test/fixtures/bimbel/$nama.json').readAsStringSync());

typedef Kasus = ({String nama, String id, Map<String, dynamic> data});

List<Kasus> kasus(String berkas, String kunci) {
  final isi = muatJson(berkas) as Map<String, dynamic>;
  return [
    for (final k in isi[kunci] as List)
      // Kasus tidak sah sebagian tanpa `id` (mis. pengaturan sertifikat A-150); id bawaan cukup untuk parser.
      (nama: k['nama'] as String, id: k['id'] as String? ?? 'tanpa-id', data: hidrasi(k['data']) as Map<String, dynamic>),
  ];
}

List<Kasus> sah(String berkas) => kasus(berkas, 'sah');
List<Kasus> tidakSah(String berkas) => kasus(berkas, 'tidakSah');

Kasus satu(String berkas, String nama) => sah(berkas).firstWhere((k) => k.nama == nama, orElse: () => throw StateError('Fixture $berkas "$nama" tidak ada'));

DateTime utc(String iso) => DateTime.parse(iso).toLocal();

Matcher samaWaktu(DateTime t) => predicate<DateTime?>((x) => x != null && x.isAtSameMomentAs(t), 'sama dengan $t');

Map<String, dynamic> callable(String callableNama, String arah, {String? aksi, String? nama}) {
  final isi = muatJson('callable') as Map<String, dynamic>;
  final semua = (isi['sah'] as List).cast<Map<String, dynamic>>();
  final cocok = semua.where((k) => k['callable'] == callableNama && k['arah'] == arah && (aksi == null || k['aksi'] == aksi) && (nama == null || k['nama'] == nama));
  return cocok.first['data'] as Map<String, dynamic>;
}

void main() {
  group('enum cocok dengan Kontrak', () {
    test('nilai enum sama dengan daftar di kontrak, urutan sama', () {
      expect(PeranProgram.values.map((e) => e.nilai), Kontrak.daftarPeran);
      expect(StatusProgram.values.map((e) => e.nilai), Kontrak.daftarStatusProgram);
      expect(TampilNama.values.map((e) => e.nilai), Kontrak.daftarTampilNama);
      expect(JenisMateri.values.map((e) => e.nilai), Kontrak.daftarJenisMateri);
      expect(StatusAbstrak.values.map((e) => e.nilai), Kontrak.daftarStatusAbstrak);
      expect(StatusBank.values.map((e) => e.nilai), Kontrak.daftarStatusBank);
      expect(StatusAbsen.values.map((e) => e.nilai), Kontrak.daftarStatusAbsen);
      expect(AlasanAbsen.values.map((e) => e.nilai), Kontrak.daftarAlasanAbsen);
      expect(CaraHadir.values.map((e) => e.nilai), Kontrak.daftarCaraHadir);
      expect(StatusPendaftar.values.map((e) => e.name), Kontrak.daftarStatusPendaftar);
      expect(JenisProgram.values.map((e) => e.name), Kontrak.daftarJenisProgram);
      expect(TipeSoal.values.map((e) => e.name), Kontrak.daftarTipeSoal);
    });

    test('peran dan status tidak dikenal memakai nilai paling aman', () {
      expect(PeranProgram.dari(null), PeranProgram.peserta);
      expect(PeranProgram.dari(''), PeranProgram.peserta);
      expect(PeranProgram.dari('admin'), PeranProgram.peserta);
      expect(PeranProgram.dariTepat('admin'), isNull);
      expect(PeranProgram.dariTepat('tentor'), PeranProgram.tentor);
      expect(PeranProgram.tentor.staf, isTrue);
      expect(PeranProgram.peserta.staf, isFalse);
      expect(StatusProgram.dari('aneh'), StatusProgram.draf);
      expect(StatusBank.dari('perlu_revisi'), StatusBank.perluRevisi);
      expect(StatusBank.dari('aneh'), StatusBank.draf);
      expect(StatusBank.perluRevisi.nilai, 'perlu_revisi');
      expect(StatusAbstrak.dari(null), StatusAbstrak.diajukan);
      expect(JenisMateri.dari('aneh'), JenisMateri.catatan);
    });

    test('mapel bawaan mengikuti kontrak', () {
      final bawaan = Mapel.bawaan;
      expect(bawaan.length, Kontrak.mapelBawaan.length);
      expect(bawaan.map((m) => m.id), Kontrak.mapelBawaan.map((m) => m.id));
      expect(bawaan.first.nama, 'Penalaran Umum');
      expect(bawaan.first.tampil, 'PU');
    });
  });

  group('program', () {
    test('semua fixture sah terbaca dan putaran keMap/dariMap stabil', () {
      for (final k in sah('program')) {
        final p = ProgramBimbel.dariMap(k.id, k.data);
        expect(p.id, k.id, reason: k.nama);
        expect(p.judul, k.data['judul'], reason: k.nama);
        final peta = p.keMap();
        expect(Kontrak.daftarKunciPerubahanProgram, containsAll(peta.keys), reason: '${k.nama}: kunci di luar kontrak');
        expect(Kontrak.daftarKunciPerubahanProgram.toSet(), peta.keys.toSet(), reason: '${k.nama}: kunci perubahan lengkap');
        final ulang = ProgramBimbel.dariMap(k.id, peta);
        expect(ulang.keMap(), peta, reason: k.nama);
      }
    });

    test('urutProgram: terbaru dulu, tanpa tanggal paling bawah, lalu id; daftar asalnya tidak diubah', () {
      ProgramBimbel p(String id, [DateTime? dibuat]) => ProgramBimbel(id: id, judul: 'Bimbel', dibuat: dibuat);
      final asal = [p('a', DateTime.utc(2026)), p('d'), p('c'), p('z', DateTime.utc(2027)), p('b', DateTime.utc(2026))];
      expect(urutProgram(asal).map((x) => x.id), ['z', 'a', 'b', 'c', 'd']);
      expect(asal.map((x) => x.id), ['a', 'd', 'c', 'z', 'b']);
    });

    test('judulDenganStatus: program terbit cukup judulnya, selain itu ditambah statusnya', () {
      String judul(StatusProgram s) => judulDenganStatus(ProgramBimbel(id: 'p', judul: 'Bimbel 2027', status: s));
      expect(judul(StatusProgram.terbit), 'Bimbel 2027');
      expect(judul(StatusProgram.draf), 'Bimbel 2027 (draf)');
      expect(judul(StatusProgram.selesai), 'Bimbel 2027 (selesai)');
      expect(judul(StatusProgram.dihapus), 'Bimbel 2027 (sedang dihapus)');
    });

    test('judulDenganStatus: program uji coba ditandai, dan tanpa judul memakai id-nya (A-200)', () {
      expect(judulDenganStatus(const ProgramBimbel(id: 'p', judul: 'Bimbel 2027', status: StatusProgram.terbit, uji: true)), 'Bimbel 2027 (uji coba)');
      expect(judulDenganStatus(const ProgramBimbel(id: 'p', judul: 'Bimbel 2027', uji: true)), 'Bimbel 2027 (draf, uji coba)');
      expect(judulDenganStatus(const ProgramBimbel(id: 'p-1', judul: '  ')), 'p-1 (draf)');
    });

    test('semua fixture tidak sah tetap terbaca tanpa melempar', () {
      for (final berkas in ['program', 'pendaftar', 'pertemuan', 'slot', 'keanggotaan', 'absen', 'skor', 'abstrak', 'koreksi', 'kampanye', 'hadiah', 'materi', 'meet', 'bank-soal']) {
        expect(tidakSah(berkas), isNotEmpty, reason: berkas);
      }
      for (final k in tidakSah('program')) {
        expect(() => ProgramBimbel.dariMap(k.id, k.data).keMap(), returnsNormally, reason: k.nama);
      }
    });

    test('seminar: cermin absen terbaca, tidak dikirim keMap, dan absenSeminarTerbukaPada', () {
      final buka = ProgramBimbel.dariMap('seminar-1', satu('program', 'seminar dengan absen dibuka').data);
      expect(buka.jenis, JenisProgram.seminar);
      expect(buka.absenDibuka, isTrue);
      expect(buka.absenSampai, samaWaktu(DateTime.utc(2027, 3, 6, 5)));
      expect(buka.bukaKe, 1);
      expect(buka.absenSeminarTerbukaPada(DateTime.utc(2027, 3, 6, 4, 59)), isTrue);
      expect(buka.absenSeminarTerbukaPada(DateTime.utc(2027, 3, 6, 5)), isFalse, reason: 'tepat absenSampai sudah tertutup');
      for (final k in ['absenDibuka', 'absenSampai', 'bukaKe']) {
        expect(buka.keMap().containsKey(k), isFalse, reason: '$k hanya ditulis server');
      }

      final tutup = ProgramBimbel.dariMap('seminar-1', satu('program', 'seminar dengan absen ditutup setelah dibuka ulang').data);
      expect(tutup.absenDibuka, isFalse);
      expect(tutup.bukaKe, 2);
      expect(tutup.absenSeminarTerbukaPada(DateTime.utc(2027, 3, 6, 1)), isFalse, reason: 'ditutup walau sebelum absenSampai');

      final lama = ProgramBimbel.dariMap('seminar-1', satu('program', 'seminar lama dengan kuota besar').data);
      expect(lama.absenDibuka, isFalse);
      expect(lama.absenSampai, isNull);
      expect(lama.bukaKe, 0);
      expect(lama.absenSeminarTerbukaPada(DateTime.utc(2027, 3, 6, 1)), isFalse);

      // Bimbel tidak pernah terbuka untuk absen seminar, walau dokumennya (tidak sah) memuat cermin.
      final bimbel = ProgramBimbel.dariMap('p', {'jenis': 'bimbel', 'absenDibuka': true, 'absenSampai': Timestamp.fromDate(DateTime.utc(2099))});
      expect(bimbel.absenSeminarTerbukaPada(DateTime.utc(2027)), isFalse);
    });

    test('program bimbel lengkap: mapel, kelas, fase, poin, aturan per peran', () {
      final k = satu('program', 'bimbel lengkap 7 mapel 2 kelas 3 fase');
      final p = ProgramBimbel.dariMap(k.id, k.data);
      expect(p.jenis, JenisProgram.bimbel);
      expect(p.bimbel, isTrue);
      expect(p.status, StatusProgram.terbit);
      expect(p.terbit, isTrue);
      expect(p.uji, isTrue);
      expect(p.kelas, ['A', 'B']);
      expect(p.mapel.map((m) => m.id), Kontrak.mapelBawaan.map((m) => m.id));
      expect(p.namaMapel('pk'), 'Pengetahuan Kuantitatif');
      expect(p.namaMapel('xx'), 'xx');
      expect(p.mapelId('pm')?.singkatan, 'PM');
      expect(p.fase.map((f) => f.no), [1, 2, 3]);
      expect(p.faseNomor(2)?.mulai, '2027-03-15');
      expect(p.faseNomor(9), isNull);
      expect(p.fase.every((f) => f.rentangSah), isTrue);
      expect(p.berakhir, samaWaktu(DateTime.utc(2027, 4, 26)));
      expect(p.poin.hadir, Kontrak.poinBawaanHadir);
      expect(p.poin.kodeDetik, Kontrak.poinBawaanKodeDetik);
      expect(p.tampilNama, TampilNama.singkat);
      expect(p.pertemuanDibuat, isTrue);
      expect(p.panduan(PeranProgram.tentor), 'Panduan tentor.');
      expect(p.panduan(PeranProgram.peserta), 'Panduan peserta.');
      expect(p.tokenKonkurensi, p.diperbarui!.millisecondsSinceEpoch);

      final peserta = p.aturan(PeranProgram.peserta);
      expect(peserta.kuota, 200);
      expect(peserta.seleksiManual, isTrue);
      expect(peserta.buka, samaWaktu(DateTime.utc(2027, 1, 5, 1)));
      expect(peserta.tutup, samaWaktu(DateTime.utc(2027, 2, 20, 16, 59)));
      expect(peserta.info, startsWith('Terbuka untuk siswa'));
      expect(peserta.pertanyaan.single.id, 'asal');
      expect(peserta.pertanyaan.single.wajib, isFalse);
      expect(peserta.pertanyaan.single.maks, 300);

      final tentor = p.aturan(PeranProgram.tentor);
      expect(tentor.kuota, 14);
      expect(tentor.seleksiManual, isTrue, reason: 'seleksi staf selalu manual');
      expect(tentor.pertanyaan, isEmpty);
      expect(p.aturan(PeranProgram.fasilitator).kuota, 14);
    });

    test('keMap mempertahankan nilai sumber untuk kolom yang dikirim ke simpan', () {
      final k = satu('program', 'bimbel lengkap 7 mapel 2 kelas 3 fase');
      final peta = ProgramBimbel.dariMap(k.id, k.data).keMap();
      expect(peta['judul'], k.data['judul']);
      expect(peta['kelas'], k.data['kelas']);
      expect(peta['mapel'], k.data['mapel']);
      expect(peta['fase'], k.data['fase']);
      expect(peta['poin'], k.data['poin']);
      expect(peta['panduan'], k.data['panduan']);
      expect(peta['kuota'], 200);
      expect(peta['seleksi'], 'manual');
      expect(peta['status'], 'terbit');
      expect(peta['tampilNama'], 'singkat');
      expect(peta['buka'], (k.data['buka'] as Timestamp).millisecondsSinceEpoch);
      expect(peta['berakhir'], (k.data['berakhir'] as Timestamp).millisecondsSinceEpoch);
      final pend = peta['pendaftaran'] as Map;
      expect(pend.keys, Kontrak.daftarPeran);
      expect((pend['tentor'] as Map)['kuota'], 14);
      expect((pend['tentor'] as Map)['buka'], (k.data['pendaftaran']['tentor']['buka'] as Timestamp).millisecondsSinceEpoch);
      expect((pend['peserta'] as Map).keys, ['info', 'pertanyaan', 'jenjang'], reason: 'buka, tutup, kuota peserta ada di tingkat atas');
    });

    test('program draf kosong dan seminar lama tidak mengarang tanggal', () {
      final draf = ProgramBimbel.dariMap('x', satu('program', 'bimbel draf kosong').data);
      expect(draf.status, StatusProgram.draf);
      expect(draf.kelas, isEmpty);
      expect(draf.mapel, isEmpty);
      expect(draf.fase, isEmpty);
      expect(draf.berakhir, isNull);
      expect(draf.aturan(PeranProgram.peserta).buka, isNull);
      expect(draf.aturan(PeranProgram.peserta).tutup, isNull);
      expect(draf.aturan(PeranProgram.tentor).periodeDiatur, isFalse);
      expect(draf.aturan(PeranProgram.tentor).status(DateTime(2027)), StatusPendaftaran.belumDiatur);
      expect(draf.poin.keMap(), const PengaturanPoin().keMap());
      expect(draf.tokenKonkurensi, isNotNull);
      expect(draf.aktif(DateTime(2100)), isTrue, reason: 'tanpa berakhir, status draf tidak berakhir');

      final seminar = ProgramBimbel.dariMap('seminar-1', satu('program', 'seminar lama dengan kuota besar').data);
      expect(seminar.jenis, JenisProgram.seminar);
      expect(seminar.bimbel, isFalse);
      expect(seminar.waktuAcara, isNotEmpty);
      expect(seminar.tempat, isNotEmpty);
      expect(seminar.aturan(PeranProgram.peserta).kuota, greaterThan(0));
    });

    test('tampilNama lengkap, rekaman diturunkan, dan batas pertanyaan', () {
      final a = ProgramBimbel.dariMap('x', satu('program', 'tampilNama lengkap dan rekaman diturunkan').data);
      expect(a.tampilNama, TampilNama.lengkap);
      expect(a.rekamanDiturunkan, samaWaktu(DateTime.utc(2028, 5, 1)));
      final b = ProgramBimbel.dariMap('x', satu('program', 'lima belas pertanyaan, lima di antaranya unggahan').data);
      expect(b.aturan(PeranProgram.peserta).pertanyaan.length, Kontrak.batasPendaftaranPertanyaanMaks);
      final c = ProgramBimbel.dariMap('x', satu('program', 'abstrakHari 30 menggeser batas berakhir').data);
      expect(c.poin.abstrakHari, 30);
    });

    test('seleksi peserta: hanya "otomatis" yang dibaca otomatis', () {
      bool manual(Object? seleksi) => ProgramBimbel.dariMap('x', {'seleksi': seleksi}).aturan(PeranProgram.peserta).seleksiManual;
      expect(manual('otomatis'), isFalse);
      expect(manual('manual'), isTrue);
      expect(manual(null), isTrue);
      expect(manual(7), isTrue);
    });

    test('berakhir dan aktif mengikuti definisi kontrak bagian 1', () {
      final batas = DateTime.utc(2027, 4, 26);
      ProgramBimbel buat(String status, {DateTime? berakhir}) => ProgramBimbel(id: 'p', status: StatusProgram.dari(status), berakhir: berakhir);

      final terbit = buat('terbit', berakhir: batas);
      expect(terbit.sudahBerakhir(batas.subtract(const Duration(milliseconds: 1))), isFalse);
      expect(terbit.sudahBerakhir(batas), isTrue, reason: 'sekarang >= berakhir');
      expect(terbit.aktif(batas.subtract(const Duration(milliseconds: 1))), isTrue);
      expect(terbit.aktif(batas), isFalse);

      final selesai = buat('selesai', berakhir: batas);
      expect(selesai.sudahBerakhir(DateTime.utc(2027)), isTrue, reason: 'selesai final walau berakhir belum lewat');
      expect(selesai.aktif(DateTime.utc(2027)), isFalse);

      final dihapus = buat('dihapus');
      expect(dihapus.sudahBerakhir(DateTime.utc(2027)), isFalse);
      expect(dihapus.aktif(DateTime.utc(2027)), isFalse, reason: 'dihapus bukan aktif');

      final tanpaBatas = buat('terbit');
      expect(tanpaBatas.sudahBerakhir(DateTime.utc(2100)), isFalse);
      expect(tanpaBatas.aktif(DateTime.utc(2100)), isTrue);
    });

    test('faseBerjalan memakai hari WIB penuh', () {
      final p = ProgramBimbel.dariMap('x', satu('program', 'bimbel lengkap 7 mapel 2 kelas 3 fase').data);
      // Fase 1: 2027-03-01 .. 2027-03-14 WIB. 00:00 WIB 2027-03-01 = 2027-02-28T17:00Z.
      expect(p.faseBerjalan(DateTime.utc(2027, 2, 28, 16, 59, 59)), isNull);
      expect(p.faseBerjalan(DateTime.utc(2027, 2, 28, 17))?.no, 1);
      expect(p.faseBerjalan(DateTime.utc(2027, 3, 14, 16, 59, 59))?.no, 1);
      expect(p.faseBerjalan(DateTime.utc(2027, 3, 14, 17))?.no, 2, reason: '00:00 WIB 15 Maret masuk fase 2');
      expect(p.faseBerjalan(DateTime.utc(2027, 4, 11, 17)), isNull, reason: 'setelah fase terakhir');
    });
  });

  group('pertanyaan dan jenjang pendaftaran', () {
    test('semua jenis pertanyaan terbaca dan disimpan ulang apa adanya', () {
      final data = satu('program', 'seminar dengan jenjang dan semua jenis pertanyaan').data;
      final a = ProgramBimbel.dariMap('x', data).aturan(PeranProgram.peserta);
      final sumber = ((data['pendaftaran'] as Map)['peserta'] as Map)['pertanyaan'] as List;
      expect([for (final q in a.pertanyaan) q.jenis.name], [for (final q in sumber) (q as Map)['jenis']]);
      for (var i = 0; i < sumber.length; i++) {
        final peta = a.pertanyaan[i].keMap();
        for (final e in (sumber[i] as Map).entries) {
          expect(peta[e.key], e.value, reason: '${a.pertanyaan[i].id}.${e.key}');
        }
      }
    });

    test('jenjang disusun menurut urutan kontrak, nilai asing dibuang, kosong berarti tertutup', () {
      final a = AturanPeran.dariMap({'jenjang': ['s2', 'aneh', 'sma']});
      expect(a.jenjang, [Kontrak.jenjangSma, Kontrak.jenjangS2]);
      expect(a.menerima(Kontrak.jenjangSma), isTrue);
      expect(a.menerima(Kontrak.jenjangGapYear), isFalse);
      expect(AturanPeran.dariMap(const {}).menerima(Kontrak.jenjangSma), isFalse);
    });
  });

  group('fase', () {
    test('awal dan akhir cocok dengan vektor tanggal WIB', () {
      final vektor = (muatJson('vektor-validasi') as Map<String, dynamic>)['tanggalWib'] as List;
      for (final v in vektor.cast<Map<String, dynamic>>()) {
        final tanggal = v['tanggal'] as String;
        final f = Fase(no: 1, mulai: tanggal, selesai: tanggal);
        if (v['valid'] == true) {
          expect(Fase.tanggal(tanggal), isNotNull, reason: tanggal);
          expect(f.awal!.millisecondsSinceEpoch, v['awalHariMs'], reason: 'awal $tanggal');
          expect(f.akhir!.millisecondsSinceEpoch, v['akhirFaseMs'], reason: 'akhir $tanggal');
        } else {
          expect(Fase.tanggal(tanggal), isNull, reason: '"$tanggal"');
          expect(f.awal, isNull, reason: '"$tanggal"');
          expect(f.akhir, isNull, reason: '"$tanggal"');
          expect(f.rentangSah, isFalse, reason: '"$tanggal"');
        }
      }
    });

    test('pertemuanDalam cocok dengan vektor batas fase', () {
      final vektor = (muatJson('vektor-validasi') as Map<String, dynamic>)['pertemuanDalamFase'] as List;
      for (final v in vektor.cast<Map<String, dynamic>>()) {
        final fase = v['fase'] as Map<String, dynamic>;
        final f = Fase(no: 1, mulai: fase['mulai'] as String, selesai: fase['selesai'] as String);
        final mulai = DateTime.fromMillisecondsSinceEpoch(v['mulaiMs'] as int);
        final selesai = DateTime.fromMillisecondsSinceEpoch(v['selesaiMs'] as int);
        expect(f.pertemuanDalam(mulai, selesai), v['valid'], reason: '${v['catatan'] ?? v}');
      }
    });

    test('rentang, jumlah hari, dan tanggal rusak', () {
      const f = Fase(no: 1, nama: 'Fase 1', mulai: '2027-03-01', selesai: '2027-03-14');
      expect(f.rentangSah, isTrue);
      expect(f.jumlahHari, 14);
      expect(const Fase(no: 1, mulai: '2027-03-15', selesai: '2027-03-15').jumlahHari, 1);
      expect(const Fase(no: 1, mulai: '2027-03-15', selesai: '2027-03-14').rentangSah, isFalse);
      expect(const Fase(no: 1, mulai: '2027-03-15', selesai: '2027-03-14').jumlahHari, 0);
      expect(const Fase(no: 1, mulai: '', selesai: '').awal, isNull);
      expect(const Fase(no: 1, mulai: '2027-02-30', selesai: '2027-03-01').rentangSah, isFalse);
      expect(f.mencakup(DateTime.utc(2027, 3, 1, 5)), isTrue);
      expect(const Fase(no: 1).mencakup(DateTime.utc(2027, 3, 1)), isFalse);
      expect(Fase.dariMap(f.keMap()).keMap(), f.keMap());
    });
  });

  group('aturan peran dan poin', () {
    test('status pendaftaran di batas buka dan tutup', () {
      final buka = DateTime.utc(2027, 1, 5, 1);
      final tutup = DateTime.utc(2027, 2, 20, 16, 59);
      final a = AturanPeran(buka: buka, tutup: tutup, kuota: 10);
      expect(a.status(buka.subtract(const Duration(milliseconds: 1))), StatusPendaftaran.belumBuka);
      expect(a.status(buka), StatusPendaftaran.dibuka);
      expect(a.status(tutup.subtract(const Duration(milliseconds: 1))), StatusPendaftaran.dibuka);
      expect(a.status(tutup), StatusPendaftaran.ditutup);
      expect(a.sedangDibuka(buka), isTrue);
      expect(a.sedangDibuka(tutup), isFalse);
      expect(AturanPeran(buka: buka).status(buka), StatusPendaftaran.belumDiatur, reason: 'tutup kosong');
    });

    test('kuota penuh menghitung terisi >= kuota; kuota 0 tanpa batas', () {
      const a = AturanPeran(kuota: 3);
      expect(a.penuh(2), isFalse);
      expect(a.penuh(3), isTrue);
      expect(a.penuh(4), isTrue);
      expect(const AturanPeran().penuh(1000), isFalse);
    });

    test('penghitung per peran', () {
      const h = Penghitung(peserta: 5, tentor: 2, fasilitator: 1);
      expect(h.untuk(PeranProgram.peserta), 5);
      expect(h.untuk(PeranProgram.tentor), 2);
      expect(h.untuk(PeranProgram.fasilitator), 1);
      expect(h.kosong, isFalse);
      expect(const Penghitung().kosong, isTrue);
      final p = ProgramBimbel.dariMap('x', {'jumlahPendaftar': 9, 'jumlahTentor': 3.0, 'jumlahFasilitator': 'x'});
      expect(p.penghitung.peserta, 9);
      expect(p.penghitung.tentor, 3);
      expect(p.penghitung.fasilitator, 0);
    });

    test('poin hilang atau salah tipe memakai bawaan kontrak; salin dan keMap berputar', () {
      final p = PengaturanPoin.dariMap({'hadir': 20, 'kodeDetik': 'x', 'abstrakHari': 30.0});
      expect(p.hadir, 20);
      expect(p.kodeDetik, Kontrak.poinBawaanKodeDetik);
      expect(p.abstrakHari, 30);
      expect(p.bonusMaks, Kontrak.poinBawaanBonusMaks);
      expect(p.salin(hadir: 7).hadir, 7);
      expect(p.salin(hadir: 7).abstrakHari, 30);
      expect(PengaturanPoin.dariMap(p.keMap()).keMap(), p.keMap());
      expect(const PengaturanPoin().keMap(), {
        'hadir': 10,
        'lintasKelas': 0,
        'bonusMaks': 5,
        'kodeDetik': 60,
        'absenMenit': 120,
        'abstrak': 5,
        'abstrakHari': 14,
      });
    });

    test('pertanyaan: bawaan maks 300 dan putaran', () {
      final q = Pertanyaan.dariMap({'id': 'asal', 'label': 'Dari mana?'});
      expect(q.wajib, isFalse);
      expect(q.maks, 300);
      expect(Pertanyaan.dariMap(q.keMap()).keMap(), q.keMap());
    });
  });

  group('pertemuan', () {
    test('semua fixture sah terbaca', () {
      for (final k in sah('pertemuan')) {
        final p = Pertemuan.dariMap(k.id, k.data);
        expect(p.kelas, k.data['kelas'], reason: k.nama);
        expect(p.mapel, k.data['mapel'], reason: k.nama);
        expect(p.fase, k.data['fase'], reason: k.nama);
        expect(p.id, Pertemuan.buatId(p.kelas, p.mapel, p.fase), reason: k.nama);
      }
    });

    test('uraiId dan fallback dari id bila kolom hilang', () {
      expect(Pertemuan.uraiId('A_pu_1'), (kelas: 'A', mapel: 'pu', fase: 1));
      expect(Pertemuan.uraiId('B_lbe_12'), (kelas: 'B', mapel: 'lbe', fase: 12));
      expect(Pertemuan.uraiId('A_pu'), isNull);
      expect(Pertemuan.uraiId('a_b_c_d'), isNull);
      final p = Pertemuan.dariMap('B_lbe_3', const {});
      expect(p.kelas, 'B');
      expect(p.mapel, 'lbe');
      expect(p.fase, 3);
      expect(p.mulai, isNull, reason: 'tanggal hilang tetap null');
      expect(p.dibuat, isNull);
      expect(p.status(DateTime.utc(2027)), StatusPertemuan.belumDijadwalkan);
    });

    test('status di batas jendela: terjadwal, absen terbuka, selesai', () {
      final belum = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'belum dijadwalkan').data);
      expect(belum.terjadwal, isFalse);
      expect(belum.status(DateTime.utc(2100)), StatusPertemuan.belumDijadwalkan);

      final jadwal = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'terjadwal dua jam').data);
      final mulai = utc('2027-03-01T01:00:00Z');
      final selesai = utc('2027-03-01T03:00:00Z');
      const ms = Duration(milliseconds: 1);
      expect(jadwal.status(mulai.subtract(const Duration(days: 1))), StatusPertemuan.terjadwal);
      expect(jadwal.status(mulai), StatusPertemuan.terjadwal);
      expect(jadwal.status(selesai.subtract(ms)), StatusPertemuan.terjadwal);
      expect(jadwal.status(selesai), StatusPertemuan.selesai, reason: 'tepat pada selesai');
      expect(jadwal.status(selesai.add(ms)), StatusPertemuan.selesai);

      final buka = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'absen terbuka').data);
      expect(buka.absenSampai, samaWaktu(selesai));
      expect(buka.status(mulai), StatusPertemuan.absenTerbuka);
      expect(buka.status(selesai.subtract(ms)), StatusPertemuan.absenTerbuka);
      expect(buka.status(selesai), StatusPertemuan.selesai, reason: 'tepat pada absenSampai absen sudah tertutup');
      expect(buka.absenTerbuka(selesai), isFalse);
      expect(buka.absenTerbuka(selesai.subtract(ms)), isTrue);
    });

    test('absen terbuka bisa melewati jam selesai; absenDibuka basi dianggap tertutup', () {
      final dasar = Map<String, dynamic>.from(satu('pertemuan', 'absen terbuka').data);
      final selesai = utc('2027-03-01T03:00:00Z');
      final lewat = selesai.add(const Duration(hours: 1));

      final panjang = Pertemuan.dariMap('A_pu_1', {...dasar, 'absenSampai': Timestamp.fromDate(lewat)});
      expect(panjang.status(selesai.add(const Duration(minutes: 30))), StatusPertemuan.absenTerbuka);
      expect(panjang.status(lewat), StatusPertemuan.selesai);

      final basi = Pertemuan.dariMap('A_pu_1', {...dasar, 'absenSampai': Timestamp.fromDate(utc('2027-03-01T02:00:00Z'))});
      expect(basi.absenDibuka, isTrue);
      expect(basi.status(utc('2027-03-01T02:00:00Z')), StatusPertemuan.terjadwal, reason: 'absenSampai lewat tetapi jadwal belum selesai');
      expect(basi.status(selesai), StatusPertemuan.selesai);

      final tanpaBatas = Pertemuan.dariMap('A_pu_1', {...dasar, 'absenSampai': null});
      expect(tanpaBatas.absenTerbuka(utc('2027-03-01T02:00:00Z')), isFalse, reason: 'absenSampai null berarti tertutup');

      final ditutup = Pertemuan.dariMap('A_pu_1', {...dasar, 'absenDibuka': false});
      expect(ditutup.status(utc('2027-03-01T02:00:00Z')), StatusPertemuan.terjadwal);
    });

    test('riwayat geser jadwal (A-122): entri terbaca; geserTerakhir hanya bila mulaiBaru sama dengan mulai sekarang', () {
      final digeser = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'digeser fasilitator dengan alasan').data);
      expect(digeser.riwayatJadwal, hasLength(1));
      final e = digeser.riwayatJadwal.single;
      expect(e.mulaiLama, samaWaktu(utc('2027-03-01T01:00:00Z')));
      expect(e.selesaiLama, samaWaktu(utc('2027-03-01T03:00:00Z')));
      expect(e.mulaiBaru, samaWaktu(utc('2027-03-02T01:00:00Z')));
      expect(e.selesaiBaru, samaWaktu(utc('2027-03-02T03:00:00Z')));
      expect(e.alasan, 'Bentrok dengan ujian sekolah.');
      expect(e.olehPeran, Kontrak.olehPeranFasilitator);
      expect(e.olehAdmin, isFalse);
      expect(e.pada, isNotNull);
      expect(digeser.geserTerakhir, same(e));

      final dua = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'digeser dua kali, terakhir oleh admin').data);
      expect(dua.riwayatJadwal, hasLength(2));
      expect(dua.geserTerakhir?.olehAdmin, isTrue);
      expect(dua.geserTerakhir?.mulaiLama, samaWaktu(utc('2027-03-02T01:00:00Z')), reason: 'waktu lama = geser sebelumnya');

      // Jadwal diubah lagi lewat aturJadwal (tanpa riwayat): tanda geser tidak lagi berlaku.
      final dasar = Map<String, dynamic>.from(satu('pertemuan', 'digeser fasilitator dengan alasan').data);
      final diaturLagi = Pertemuan.dariMap('A_pu_1', {...dasar, 'mulai': Timestamp.fromDate(utc('2027-03-04T01:00:00Z'))});
      expect(diaturLagi.geserTerakhir, isNull);
      expect(Pertemuan.dariMap('A_pu_1', {...dasar, 'mulai': null}).geserTerakhir, isNull);
      expect(Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'terjadwal dua jam').data).riwayatJadwal, isEmpty);
      expect(Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'terjadwal dua jam').data).geserTerakhir, isNull);
      // Data rusak tidak melempar: bukan larik menjadi kosong; entri tanpa waktu lama tidak dianggap geser yang berlaku.
      expect(Pertemuan.dariMap('A_pu_1', {...dasar, 'riwayatJadwal': 'rusak'}).riwayatJadwal, isEmpty);
      final tanpaLama = Pertemuan.dariMap('A_pu_1', {
        ...dasar,
        'riwayatJadwal': [
          {'mulaiBaru': dasar['mulai'], 'alasan': 'x'},
        ],
      });
      expect(tanpaLama.riwayatJadwal, hasLength(1));
      expect(tanpaLama.geserTerakhir, isNull);
    });

    test('jendela buka absen fasilitator: mulai-60 menit sampai selesai+180 menit', () {
      final p = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'terjadwal dua jam').data);
      const ms = Duration(milliseconds: 1);
      final awal = utc('2027-03-01T00:00:00Z');
      final akhir = utc('2027-03-01T06:00:00Z');
      expect(p.dalamJendelaBukaAbsen(awal.subtract(ms)), isFalse);
      expect(p.dalamJendelaBukaAbsen(awal), isTrue);
      expect(p.dalamJendelaBukaAbsen(utc('2027-03-01T02:00:00Z')), isTrue);
      expect(p.dalamJendelaBukaAbsen(akhir), isTrue);
      expect(p.dalamJendelaBukaAbsen(akhir.add(ms)), isFalse);
      final belum = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'belum dijadwalkan').data);
      expect(belum.dalamJendelaBukaAbsen(awal), isFalse);
    });

    test('jendela manual fasilitator: dari mulai sampai selesai+abstrakHari hari', () {
      final p = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'terjadwal dua jam').data);
      const ms = Duration(milliseconds: 1);
      final mulai = utc('2027-03-01T01:00:00Z');
      final akhir = utc('2027-03-01T03:00:00Z').add(const Duration(days: 14));
      expect(p.dalamJendelaManual(mulai.subtract(ms), 14), isFalse, reason: 'sebelum mulai ditolak');
      expect(p.dalamJendelaManual(mulai, 14), isTrue);
      expect(p.dalamJendelaManual(akhir, 14), isTrue);
      expect(p.dalamJendelaManual(akhir.add(ms), 14), isFalse);
      expect(p.dalamJendelaManual(akhir.add(ms), 30), isTrue);
      final belum = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'belum dijadwalkan').data);
      expect(belum.dalamJendelaManual(mulai, 14), isFalse);
    });

    test('rekaman dan catatan', () {
      final p = Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'rekaman YouTube dan catatan').data);
      expect(p.adaRekaman, isTrue);
      expect(p.linkRekaman, 'https://youtu.be/abc123');
      expect(p.catatan, 'Bahan: bab 1 sampai 3.');
      expect(p.diperbaruiOleh, 'uid-fasil-1');
      expect(Pertemuan.dariMap('A_pu_1', satu('pertemuan', 'terjadwal dua jam').data).adaRekaman, isFalse);
    });
  });

  group('meet dan materi', () {
    test('meet', () {
      for (final k in sah('meet')) {
        final m = Meet.dariMap(k.id, k.data);
        expect(m.tautan, k.data['tautan'], reason: k.nama);
        expect(m.ada, isTrue);
        expect(m.keMap(), {'tautan': k.data['tautan']});
        expect(Meet.dariMap(k.id, m.keMap()).keMap(), m.keMap());
      }
      expect(Meet.dariMap('A_pu_1', const {}).ada, isFalse);
    });

    test('semua fixture materi terbaca dan keMap hanya memuat kolom isi menurut jenis', () {
      for (final k in sah('materi')) {
        final m = Materi.dariMap(k.id, k.data);
        expect(m.jenis.nilai, k.data['jenis'], reason: k.nama);
        expect(m.pertemuanId, k.data['pertemuanId'], reason: k.nama);
        expect(m.judul, k.data['judul'], reason: k.nama);
        final peta = m.keMap();
        expect(peta['jenis'], k.data['jenis']);
        final ekstra = switch (m.jenis) {
          JenisMateri.tautan => ['url'],
          JenisMateri.berkas => ['path', 'nama', 'tipe', 'ukuran'],
          JenisMateri.catatan => ['teks'],
        };
        expect(peta.keys, unorderedEquals(['pertemuanId', 'jenis', 'judul', ...ekstra]), reason: k.nama);
        expect(peta.containsKey('penulisUid'), isFalse);
        expect(Materi.dariMap(k.id, peta).keMap(), peta, reason: k.nama);
      }
    });

    test('materi: nomor, penulis dikosongkan, berkas', () {
      final tautan = Materi.dariMap('A_pu_1_1', satu('materi', 'tautan https').data);
      expect(tautan.nomor, 1);
      expect(tautan.url, startsWith('https://docs.google.com/'));
      expect(tautan.penulisUid, 'uid-tentor-1');
      expect(Materi.dariMap('A_pu_1_20', satu('materi', 'materi ke-20 (batas atas)').data).nomor, 20);
      expect(Materi.nomorDariId('A_pu_1'), 1);
      expect(Materi.nomorDariId('tanpagaris'), isNull);
      expect(Materi.buatId('A_pu_1', 3), 'A_pu_1_3');
      final berkas = Materi.dariMap('A_pu_1_2', satu('materi', 'berkas PDF').data);
      expect(berkas.path, 'materi/prog-uji-2027/A_pu_1/A_pu_1_2.pdf');
      expect(berkas.ukuran, 1048576);
      expect(berkas.tipe, 'application/pdf');
      expect(Materi.dariMap('A_pu_1_2', satu('materi', 'ukuran tepat 20 MiB').data).ukuran, Kontrak.batasMateriUkuranMaksByte);
      expect(Materi.dariMap('A_pu_1_1', satu('materi', 'penulis dikosongkan setelah akun dihapus').data).penulisUid, isNull);
      expect(Materi.dariMap('A_pu_1_7', const {}).pertemuanId, 'A_pu_1', reason: 'dari id bila kolom hilang');
    });
  });

  group('keanggotaan dan slot', () {
    test('keanggotaan: semua fixture terbaca', () {
      for (final k in sah('keanggotaan')) {
        final a = Keanggotaan.dariMap(k.id, k.data);
        expect(a.uid, k.id, reason: k.nama);
        expect(a.programId, k.data['programId'], reason: k.nama);
        expect(a.peran.nilai, k.data['peran'], reason: k.nama);
        expect(a.status.name, k.data['status'], reason: k.nama);
        expect(a.kelas, k.data['kelas'], reason: k.nama);
        expect(a.mapel, k.data['mapel'], reason: k.nama);
      }
      final peserta = Keanggotaan.dariMap('uid-peserta-2', satu('keanggotaan', 'peserta diterima berkelas').data);
      expect(peserta.diterima, isTrue);
      expect(peserta.pesertaBerkelas, isTrue);
      expect(peserta.diterimaDi('prog-uji-2027'), isTrue);
      expect(peserta.diterimaDi('prog-uji-2027', PeranProgram.peserta), isTrue);
      expect(peserta.diterimaDi('prog-uji-2027', PeranProgram.tentor), isFalse);
      expect(peserta.diterimaDi('program-lain'), isFalse);
      expect(peserta.dibuat, isNotNull);
    });

    test('keanggotaan menunggu atau tanpa kelas bukan peserta berkelas', () {
      for (final k in sah('keanggotaan')) {
        final a = Keanggotaan.dariMap(k.id, k.data);
        expect(a.pesertaBerkelas, a.diterima && a.peran == PeranProgram.peserta && a.kelas != null, reason: k.nama);
      }
      final kosong = Keanggotaan.dariMap('u', const {});
      expect(kosong.peran, PeranProgram.peserta);
      expect(kosong.status, StatusPendaftar.menunggu);
      expect(kosong.kelas, isNull);
      expect(kosong.pesertaBerkelas, isFalse);
    });

    test('slot: tim, uid, dan keadaan belum lengkap', () {
      for (final k in sah('slot')) {
        final s = Slot.dariMap(k.id, k.data);
        expect(s.kelas, k.data['kelas'], reason: k.nama);
        expect(s.mapel, k.data['mapel'], reason: k.nama);
        expect(s.id, Slot.buatId(s.kelas, s.mapel), reason: k.nama);
        expect(s.tentorUid, k.data['tentorUid'], reason: k.nama);
        expect(s.fasilitatorUid, k.data['fasilitatorUid'], reason: k.nama);
        expect(s.tentor.map((o) => o.uid), s.tentorUid, reason: k.nama);
      }
      final s = Slot.dariMap('A_pk', satu('slot', 'slot lengkap').data);
      expect(s.tentor.single.nama, 'Budi Contoh');
      expect(s.fasilitator.single.nama, 'Dewi Contoh');
      expect(s.tim(PeranProgram.tentor).single.uid, 'uid-tentor-1');
      expect(s.tim(PeranProgram.fasilitator).single.uid, 'uid-fasil-1');
      expect(s.tim(PeranProgram.peserta), isEmpty);
      expect(s.tentornya('uid-tentor-1'), isTrue);
      expect(s.tentornya('uid-fasil-1'), isFalse);
      expect(s.fasilitatornya('uid-fasil-1'), isTrue);
      expect(s.memuat('uid-fasil-1'), isTrue);
      expect(s.memuat('uid-lain'), isFalse);
      expect(s.belumLengkap, isFalse);
    });

    test('slot tanpa tim dan fallback kelas, mapel, dan larik uid', () {
      final s = Slot.dariMap('B_lbe', const {});
      expect(s.kelas, 'B');
      expect(s.mapel, 'lbe');
      expect(s.belumLengkap, isTrue);
      final dariOrang = Slot.dariMap('A_pu', {
        'tentor': [
          {'uid': 't1', 'nama': 'T'},
        ],
      });
      expect(dariOrang.tentorUid, ['t1'], reason: 'larik uid diturunkan bila hilang');
      expect(Orang.dariMap(const Orang(uid: 'a', nama: 'B').keMap()).nama, 'B');
    });
  });

  group('absen, skor, koreksi, abstrak', () {
    test('absen: semua fixture terbaca', () {
      for (final k in sah('absen')) {
        final a = Absen.dariMap(k.id, k.data);
        expect(a.uid, k.data['uid'], reason: k.nama);
        expect(a.pertemuanId, k.data['pertemuanId'], reason: k.nama);
        expect(a.kelasAsal, k.data['kelasAsal'], reason: k.nama);
        expect(a.poinDasar, k.data['poinDasar'], reason: k.nama);
        expect(a.poin, (k.data['poinDasar'] as int) + (k.data['poinBonus'] as int), reason: k.nama);
        expect(a.waktu, isNotNull, reason: k.nama);
      }
      final lintas = Absen.dariMap('A_pu_1_uid-peserta-2', satu('absen', 'lintas kelas').data);
      expect(lintas.lintasKelas, isTrue);
      expect(lintas.kelasAsal, 'B');
      expect(lintas.kelasPertemuan, 'A');
      final bonus = Absen.dariMap('x', satu('absen', 'dengan bonus dan jejak bonus').data);
      expect(bonus.poin, 15);
      expect(bonus.bonusOlehUid, 'uid-fasil-1');
      expect(bonus.bonusPada, isNotNull);
      final manual = Absen.dariMap('x', satu('absen', 'hadir manual dengan jejak').data);
      expect(manual.manual, isTrue);
      expect(manual.manualOlehUid, 'uid-fasil-1');
      expect(Absen.dariMap('x', satu('absen', 'absen program uji').data).uji, isTrue);
      expect(Absen.dariMap('x', satu('absen', 'bonus dikosongkan').data).bonusOlehUid, isNull);
      expect(Absen.dariMap('x', satu('absen', 'absen biasa').data).manual, isFalse);
    });

    test('absen: waktu hilang tetap null dan uid diambil dari id', () {
      final a = Absen.dariMap('A_pu_1_uid-peserta-9', const {});
      expect(a.waktu, isNull);
      expect(a.uid, 'uid-peserta-9');
      expect(a.pertemuanId, 'A_pu_1');
      expect(Absen.buatId('A_pu_1', 'uid-peserta-9'), 'A_pu_1_uid-peserta-9');
      expect(Absen.dariMap('A_pu_1_uid_dengan_garis', const {}).uid, 'uid_dengan_garis');
    });

    test('skor: semua fixture terbaca; poin tampil tidak negatif', () {
      for (final k in sah('skor')) {
        final s = Skor.dariMap(k.id, k.data);
        expect(s.uid, k.id, reason: k.nama);
        expect(s.nama, k.data['nama'], reason: k.nama);
        expect(s.poin, k.data['poin'], reason: k.nama);
        expect(s.hadir, k.data['hadir'], reason: k.nama);
        expect(s.hadiah, k.data['hadiah'] ?? 0, reason: k.nama);
        expect(s.poinDasarTotal, s.poin - s.bonus - s.abstrak - s.hadiah - s.koreksi, reason: k.nama);
      }
      final biasa = Skor.dariMap('uid-peserta-2', satu('skor', 'skor biasa').data);
      expect(biasa.poinTampil, 25);
      expect(biasa.poinDasarTotal, 20);
      expect(biasa.hadiah, 0, reason: 'skor lama tanpa kolom hadiah dibaca 0');
      expect(biasa.kelas, 'A');
      final berhadiah = Skor.dariMap('uid-peserta-2', satu('skor', 'skor dengan hadiah kampanye').data);
      expect(berhadiah.hadiah, 50);
      expect(berhadiah.poinDasarTotal, 20);
      final negatif = Skor.dariMap('u', {'poin': -5, 'koreksi': -15, 'abstrak': 0, 'bonus': 0});
      expect(negatif.poin, -5, reason: 'disimpan tanpa klem');
      expect(negatif.poinTampil, 0);
      expect(negatif.poinDasarTotal, 10);
      expect(Skor.dariMap('u', const {}).kelas, isNull);
    });

    test('kampanye dan hadiah: semua fixture terbaca', () {
      for (final k in sah('kampanye')) {
        final c = Kampanye.dariMap(k.id, k.data);
        expect(c.judul, k.data['judul'], reason: k.nama);
        expect(c.keterangan, k.data['keterangan'], reason: k.nama);
        expect(c.dibatalkan, k.data['status'] == 'dibatalkan', reason: k.nama);
        final sumber = k.data['sumber'] as Map?;
        expect(c.sumber?.ujianId, sumber?['ujianId'], reason: k.nama);
        expect(c.sumber?.judulUjian, sumber?['judulUjian'], reason: k.nama);
        expect(c.jumlahPenerima, k.data['jumlahPenerima'], reason: k.nama);
        expect(c.totalPoin, k.data['totalPoin'], reason: k.nama);
        expect(c.dibuat, isNotNull, reason: k.nama);
      }
      for (final k in sah('hadiah')) {
        final h = Hadiah.dariMap(k.id, k.data);
        expect(h.uid, k.data['uid'], reason: k.nama);
        expect(h.kampanyeId, k.data['kampanyeId'], reason: k.nama);
        expect(h.judul, k.data['judul'], reason: k.nama);
        expect(h.catatan, k.data['catatan'], reason: k.nama);
        expect(h.poin, k.data['poin'], reason: k.nama);
        expect(h.olehUid, k.data['olehUid'], reason: k.nama);
        expect(h.waktu, isNotNull, reason: k.nama);
      }
      final kosong = Kampanye.dariMap('x', const {'status': 'tak-dikenal', 'sumber': {'judulUjian': 'tanpa id'}});
      expect(kosong.dibatalkan, isFalse);
      expect(kosong.sumber, isNull);
      expect(Hadiah.dariMap('x', const {}).poin, 0);
    });

    test('koreksi', () {
      for (final k in sah('koreksi')) {
        final c = Koreksi.dariMap(k.id, k.data);
        expect(c.uid, k.data['uid'], reason: k.nama);
        expect(c.delta, k.data['delta'], reason: k.nama);
        expect(c.alasan, k.data['alasan'], reason: k.nama);
        expect(c.waktu, isNotNull, reason: k.nama);
      }
      expect(Koreksi.dariMap('x', const {}).waktu, isNull);
    });

    test('abstrak: semua fixture terbaca dan peninjauan', () {
      for (final k in sah('abstrak')) {
        final a = Abstrak.dariMap(k.id, k.data);
        expect(a.uid, k.data['uid'], reason: k.nama);
        expect(a.pertemuanId, k.data['pertemuanId'], reason: k.nama);
        expect(a.status.nilai, k.data['status'], reason: k.nama);
        expect(a.teks, k.data['teks'], reason: k.nama);
        expect(a.bisaDiubahPeserta, a.status != StatusAbstrak.diterima, reason: k.nama);
      }
      final diajukan = Abstrak.dariMap('A_pu_1_uid-peserta-2', satu('abstrak', 'diajukan tanpa tautan').data);
      expect(diajukan.status, StatusAbstrak.diajukan);
      expect(diajukan.tautan, isEmpty);
      expect(diajukan.ditinjauOlehUid, isNull);
      expect(diajukan.ditinjauPada, isNull);
      expect(Abstrak.dariMap('A_pu_1_uid-x', const {}).uid, 'uid-x');
      expect(Abstrak.buatId('A_pu_1', 'uid-x'), 'A_pu_1_uid-x');
    });
  });

  group('pendaftar', () {
    test('semua fixture sah terbaca menurut peran', () {
      for (final k in sah('pendaftar')) {
        final p = PendaftarProgram.dariMap(k.id, k.data);
        expect(p.uid, k.id, reason: k.nama);
        expect(p.programId, k.data['programId'], reason: k.nama);
        expect(p.email, k.data['email'], reason: k.nama);
        expect(p.status.name, k.data['status'], reason: k.nama);
        expect(p.kelas, k.data['kelas'], reason: k.nama);
        expect(p.nama, (k.data['data'] as Map)['nama'], reason: k.nama);
        expect(p.dibuat, isNotNull, reason: k.nama);
        expect(p.data.jenjang, (k.data['data'] as Map)['jenjang'], reason: k.nama);
        expect(p.data.pilihanMapel.isNotEmpty, p.peran.staf, reason: k.nama);
      }
    });

    test('seminar: hadir terbaca (QR, manual dengan olehUid, belum hadir)', () {
      final qr = PendaftarProgram.dariMap('uid-peserta-4', satu('pendaftar', 'seminar hadir lewat QR').data);
      expect(qr.jenis, JenisProgram.seminar);
      expect(qr.hadir?.cara, CaraHadir.qr);
      expect(qr.hadir?.waktu, samaWaktu(DateTime.utc(2027, 3, 6, 1, 10)));
      expect(qr.hadir?.olehUid, isNull);

      final manual = PendaftarProgram.dariMap('uid-peserta-4', satu('pendaftar', 'seminar hadir dicatat admin').data);
      expect(manual.hadir?.cara, CaraHadir.manual);
      expect(manual.hadir?.olehUid, 'uid-admin-1');

      final belum = PendaftarProgram.dariMap('uid-peserta-4', satu('pendaftar', 'seminar belum hadir dengan penghitung coba').data);
      expect(belum.hadir, isNull);
      expect(PendaftarProgram.dariMap('uid-peserta-4', satu('pendaftar', 'seminar tanpa foto dan tanpa peran').data).hadir, isNull);

      // Bentuk rusak dibaca belum hadir, bukan melempar.
      expect(HadirSeminar.dariMap({'cara': 'qr'}), isNull, reason: 'tanpa waktu');
      expect(HadirSeminar.dariMap({'waktu': Timestamp.fromDate(DateTime.utc(2027)), 'cara': 'tamu'}), isNull, reason: 'cara tidak dikenal');
      expect(HadirSeminar.dariMap('ya'), isNull);
      expect(CaraHadir.dari('kode'), CaraHadir.kode);
      expect(CaraHadir.dari('aneh'), isNull);
    });

    test('peserta di bawah 18 dengan izin orang tua', () {
      final p = PendaftarProgram.dariMap('uid-peserta-1', satu('pendaftar', 'peserta di bawah 18 dengan izin orang tua').data);
      final d = p.data;
      expect(p.peran, PeranProgram.peserta);
      expect(p.status, StatusPendaftar.menunggu);
      expect(p.kelas, isNull);
      expect(p.jenis, JenisProgram.bimbel);
      expect(p.fotoPath, 'foto/prog-uji-2027/uid-peserta-1/formal');
      expect(d.setuju.izinOrangTua, isTrue);
      expect(d.setuju.versi, Kontrak.versiKebijakan);
      expect(d.setuju.pada, samaWaktu(DateTime.utc(2027, 3, 1, 1)));
      expect(d.isian['motivasi']?.teks, isNotEmpty);
      expect(d.minat.single.kampus, 'Universitas Contoh');
      expect(d.tanggalLahir, '2010-05-17');
      expect(d.instansi, 'SMA Contoh 1');
    });

    test('peserta dewasa diterima berkelas', () {
      final p = PendaftarProgram.dariMap('uid-peserta-2', satu('pendaftar', 'peserta dewasa gap year, diterima berkelas').data);
      expect(p.status, StatusPendaftar.diterima);
      expect(p.diterima, isTrue);
      expect(p.kelas, 'A');
      expect(p.diputuskanOleh, isNotNull);
      expect(p.diputuskanPada, isNotNull);
      expect(p.data.jenjang, Kontrak.jenjangGapYear);
      expect(p.data.tahunLulus, '2025');
      expect(p.data.setuju.izinOrangTua, isFalse);
    });

    test('jawaban pilihan dan berkas', () {
      final p = PendaftarProgram.dariMap('uid-peserta-1', satu('pendaftar', 'peserta dengan jawaban pilihan dan berkas').data);
      expect(p.data.isian['pilih']?.pilihan, ['a']);
      final berkas = p.data.isian['bukti']?.berkas;
      expect(berkas?.nama, 'bukti.pdf');
      expect(berkas?.ukuran, 1234);
      expect(berkas?.path, startsWith('foto/prog-uji-2027/'));
    });

    test('peran kosong dibaca sebagai peserta; seminar tanpa peran dan foto', () {
      final kosong = PendaftarProgram.dariMap('u', satu('pendaftar', 'peran kosong dibaca sebagai peserta').data);
      expect(kosong.peran, PeranProgram.peserta);
      final seminar = PendaftarProgram.dariMap('u', satu('pendaftar', 'seminar tanpa foto dan tanpa peran').data);
      expect(seminar.peran, PeranProgram.peserta);
      expect(seminar.fotoPath, isEmpty);
      expect(seminar.data.setuju.rekaman, isNull);
      expect(seminar.data.setuju.kontrak, isNull);
      expect(seminar.nama, 'Siti Aminah');
    });

    test('staf: tentor S1, fasilitator S2 di luar negeri, dan persetujuan tampil di tim', () {
      final t = PendaftarProgram.dariMap('uid-tentor-1', satu('pendaftar', 'tentor menunggu').data);
      expect(t.peran, PeranProgram.tentor);
      expect(t.data.pilihanMapel, ['pk', 'pm']);
      expect(t.data.angkatan, '2023');
      expect(t.data.kesanggupan, isTrue);
      expect(t.data.setuju.tampilTim, isTrue);
      expect(t.data.pengalaman, isNotEmpty);
      expect(t.data.instansi, 'Universitas Contoh');
      final f = PendaftarProgram.dariMap('uid-fasil-1', satu('pendaftar', 'fasilitator diterima').data);
      expect(f.peran, PeranProgram.fasilitator);
      expect(f.diterima, isTrue);
      expect(f.data.negara, 'Singapura');
      expect(f.data.noHp, '+6591234567');
      expect(f.data.s1?.prodi, 'Matematika');
      expect(f.data.instansi, 'Institut Contoh');
      expect((f.data.isiProfil['s2'] as Map)['prodi'], 'Pendidikan');
      final tanpa = PendaftarProgram.dariMap('u', satu('pendaftar', 'staf tidak setuju tampil di tim').data);
      expect(tanpa.data.setuju.tampilTim, isFalse);
    });

    test('programId diambil dari induk bila dokumen tidak memuatnya', () {
      final p = PendaftarProgram.dariMap('u', {'peran': 'tentor'}, programIdInduk: 'prog-1');
      expect(p.programId, 'prog-1');
      expect(PendaftarProgram.dariMap('u', {'programId': 'lain'}, programIdInduk: 'prog-1').programId, 'lain');
    });

    test('keMap: isi dokumen tanpa setuju.pada, putaran stabil, dan bisa menjadi JSON', () {
      for (final k in sah('pendaftar')) {
        final p = PendaftarProgram.dariMap(k.id, k.data);
        final peta = p.data.keMap();
        final sumber = Map<String, dynamic>.from(k.data['data'] as Map);
        final setuju = Map<String, dynamic>.from(sumber['setuju'] as Map)..remove('pada');
        expect(peta, {...sumber, 'setuju': setuju}, reason: k.nama);
        expect(DataPendaftar.dariMap(peta).keMap(), peta, reason: k.nama);
        expect(() => jsonEncode(peta), returnsNormally, reason: k.nama);
      }
    });
  });

  group('bank soal', () {
    test('semua fixture sah terbaca menurut tipe dan putaran keMap/dariMap stabil', () {
      for (final k in sah('bank-soal')) {
        final b = SoalBank.dariMap(k.id, k.data);
        expect(b.id, k.id, reason: k.nama);
        expect(b.tipe.name, k.data['tipe'], reason: k.nama);
        expect(b.mapel, k.data['mapel'], reason: k.nama);
        expect(b.status.nilai, k.data['status'], reason: k.nama);
        expect(b.soal.teks, k.data['teks'], reason: k.nama);
        expect(b.soal.pembahasan, k.data['pembahasan'], reason: k.nama);
        final peta = b.keMap();
        for (final kunci in ['tipe', 'teks', 'opsi', 'pernyataan', 'labelBs', 'kunci', 'pembahasan']) {
          expect(peta[kunci], k.data[kunci], reason: '${k.nama}: $kunci');
        }
        expect(SoalBank.dariMap(k.id, peta).keMap(), peta, reason: k.nama);
        expect(b.periksa(), isNull, reason: '${k.nama}: fixture sah harus lengkap');
      }
    });

    test('kunci per tipe dan kolom khas bank', () {
      final pg = SoalBank.dariMap('s1', satu('bank-soal', 'pilihan ganda draf').data);
      expect(pg.soal.kunciPg, 'B');
      expect(pg.soal.opsi.length, 5);
      expect(pg.status, StatusBank.draf);
      expect(pg.bisaDiubahPenulis, isTrue);
      expect(pg.stimulus, isNull);
      expect(pg.penulisUid, 'uid-tentor-1');
      expect(pg.programId, 'prog-uji-2027');

      final pgk = SoalBank.dariMap('s2', satu('bank-soal', 'pilihan ganda kompleks diajukan').data);
      expect(pgk.soal.kunciPgk, ['A', 'C']);
      expect(pgk.status, StatusBank.diajukan);
      expect(pgk.bisaDiubahPenulis, isFalse);

      final bs = SoalBank.dariMap('s3', satu('bank-soal', 'benar-salah').data);
      expect(bs.soal.kunciBs, {'p1': true, 'p2': false});
      expect(bs.soal.pernyataan.length, 2);
      expect(bs.soal.labelBs, ['Benar', 'Salah']);

      final isian = SoalBank.dariMap('s4', satu('bank-soal', 'isian numerik').data);
      expect(isian.soal.kunciIsian.jawaban, ['4']);
      expect(isian.soal.kunciIsian.numerik, isTrue);

      final setuju = SoalBank.dariMap('s5', satu('bank-soal', 'disetujui dengan stimulus dan jejak pemakaian').data);
      expect(setuju.status, StatusBank.disetujui);
      expect(setuju.stimulus?.judul, 'Bacaan');
      expect(setuju.stimulus?.teks, 'Teks bacaan contoh.');
      expect(setuju.kelompok, 'g1');
      expect(setuju.tingkat, 'sedang');
      expect(setuju.dipakaiDi.single.ujianId, 'ujian-1');
      expect(setuju.dipakaiDi.single.soalId, 'b-soal-5');
      expect(setuju.ditinjauOleh, 'uid-admin-1');
      expect(setuju.ditinjauPada, isNotNull);
      final peta = setuju.keMap();
      expect(peta['stimulus'], {'judul': 'Bacaan', 'teks': 'Teks bacaan contoh.'});
      expect(peta['kelompok'], 'g1');
      expect(peta['tingkat'], 'sedang');
    });

    test('keMap hanya memuat kolom isi; kolom admin tidak dikirim tentor', () {
      for (final k in sah('bank-soal')) {
        final peta = SoalBank.dariMap(k.id, k.data).keMap();
        expect(peta.keys, unorderedEquals(['tipe', 'teks', 'opsi', 'pernyataan', 'labelBs', 'kunci', 'pembahasan', 'stimulus', 'kelompok', 'tingkat']), reason: k.nama);
        for (final terlarang in ['catatanAdmin', 'ditinjauOleh', 'ditinjauPada', 'dipakaiDi', 'status', 'penulisUid', 'mapel', 'programId']) {
          expect(peta.containsKey(terlarang), isFalse, reason: '${k.nama}: $terlarang');
        }
      }
    });

    test('butir dianonimkan setelah penulis menghapus akun', () {
      final b = SoalBank.dariMap('s6', satu('bank-soal', 'dianonimkan setelah penulis menghapus akun').data);
      expect(b.penulisUid, isNull);
      expect(b.penulisNama, isEmpty);
      expect(b.programId, isNull);
      expect(b.status, StatusBank.disetujui);
    });

    test('soal tidak lengkap dilaporkan oleh periksa', () {
      final b = SoalBank.dariMap('s7', {'mapel': 'pk', 'tipe': 'pg', 'teks': '', 'status': 'draf'});
      expect(b.periksa(), isNotNull);
      expect(SoalBank.dariMap('s8', const {}).tipe, TipeSoal.pg);
    });
  });

  group('hasil callable', () {
    test('KodeAbsen dari keluaran kodeAbsen', () {
      final k = KodeAbsen.dariMap(callable('kodeAbsen', 'keluaran'));
      expect(k.periodeDetik, 60);
      expect(k.bukaKe, 1);
      expect(k.sekarangMs, 1803863100000);
      expect(k.absenSampaiMs, 1803870000000);
      expect(k.daftar.length, 6, reason: 'jendela sekarang dan 5 berikutnya');
      expect(k.daftar.first.token.length, Kontrak.batasTokenPanjang);
      expect(k.daftar.first.kode.length, Kontrak.batasKodeDigit);
      expect(k.daftar.first.berlakuSampaiMs - k.daftar.first.mulaiMs, 2 * k.periodeDetik * 1000);
      expect(k.pada(k.sekarangMs)?.mulaiMs, 1803863100000);
      expect(k.pada(k.sekarangMs + 60000)?.mulaiMs, 1803863160000, reason: 'jendela terbaru yang sudah mulai');
      expect(k.pada(k.sekarangMs - 1), isNull, reason: 'sebelum jendela pertama');
      expect(k.pada(k.daftar.last.berlakuSampaiMs), isNull, reason: 'lewat daftar');
      expect(k.habis(k.absenSampaiMs - 1), isFalse);
      expect(k.habis(k.absenSampaiMs), isTrue);
      expect(KodeAbsen.dariMap(const {}).daftar, isEmpty);
      expect(KodeAbsen.dariMap(const {}).periodeDetik, Kontrak.poinBawaanKodeDetik);
    });

    test('HasilAbsen dari keluaran absen', () {
      final berhasil = HasilAbsen.dariMap(callable('absen', 'keluaran', nama: 'absen berhasil'));
      expect(berhasil.status, StatusAbsen.berhasil);
      expect(berhasil.sudahAbsen, isFalse);
      expect(berhasil.poin, 10);
      expect(berhasil.lintas, isFalse);
      expect(berhasil.totalPoin, 25);
      expect(berhasil.peringkat, 3);
      expect(berhasil.waktuMs, 1803863100000);
      expect(berhasil.sekarangMs, 1803863101000);
      expect(berhasil.waktu?.millisecondsSinceEpoch, 1803863100000);
      final sudah = HasilAbsen.dariMap(callable('absen', 'keluaran', nama: 'absen sudah tercatat'));
      expect(sudah.status, StatusAbsen.sudahAbsen);
      expect(sudah.sudahAbsen, isTrue);
      final manual = HasilAbsen.dariMap(callable('kelolaPresensi', 'keluaran', aksi: 'manual'));
      expect(manual.status, StatusAbsen.berhasil);
      expect(manual.poin, 10);
      expect(manual.totalPoin, isNull);
      expect(manual.peringkat, isNull);
      expect(manual.waktu, isNull);
      expect(berhasil.seminar, isFalse);
      expect(manual.seminar, isFalse);
      expect(HasilAbsen.dariMap(const {}).status, StatusAbsen.sudahAbsen, reason: 'tanpa status dikenal tidak menjanjikan poin baru');
    });

    test('HasilAbsen dari keluaran absen seminar: tanpa poin dan peringkat', () {
      final berhasil = HasilAbsen.dariMap(callable('absen', 'keluaran', nama: 'absen seminar berhasil'));
      expect(berhasil.seminar, isTrue);
      expect(berhasil.status, StatusAbsen.berhasil);
      expect(berhasil.poin, 0);
      expect(berhasil.lintas, isFalse);
      expect(berhasil.totalPoin, isNull);
      expect(berhasil.peringkat, isNull);
      expect(berhasil.waktuMs, 1804294800000);
      expect(berhasil.sekarangMs, 1804294801000);
      final sudah = HasilAbsen.dariMap(callable('absen', 'keluaran', nama: 'absen seminar sudah tercatat'));
      expect(sudah.seminar, isTrue);
      expect(sudah.sudahAbsen, isTrue);
    });

    test('AlasanAbsen dari details galat', () {
      for (final a in AlasanAbsen.values) {
        expect(AlasanAbsen.dari({'alasan': a.nilai}), a);
        expect(AlasanAbsen.dari(a.nilai), a);
        expect(a.pesan, isNotEmpty);
      }
      expect(AlasanAbsen.dari({'alasan': 'terkunci'})?.perluTunggu, isTrue);
      expect(AlasanAbsen.dari({'alasan': 'terlaluBanyak'})?.perluTunggu, isFalse);
      expect(AlasanAbsen.dari({'alasan': 'kodeTidakValid'})?.perluTunggu, isFalse);
      expect(AlasanAbsen.dari({'alasan': 'aneh'}), isNull);
      expect(AlasanAbsen.dari({'lain': 'x'}), isNull);
      expect(AlasanAbsen.dari(null), isNull);
      expect(AlasanAbsen.dari(42), isNull);
      expect(AlasanAbsen.kodeTidakValid.pesan, 'Kode tidak valid atau sudah kedaluwarsa.');
      expect(AlasanAbsen.belumDapatKelas.pesan, 'Kelasmu belum ditentukan panitia.');
      expect(AlasanAbsen.absenTutup.pesan, 'Absen belum dibuka atau sudah ditutup.');
      expect(AlasanAbsen.bukanPeserta.pesan, 'Hanya peserta program ini yang bisa absen.');
      // A-108: nilai baru dari server, ejaan dan pesannya persis kontrak.
      expect(AlasanAbsen.dari({'alasan': 'abstrakDiterima'}), AlasanAbsen.abstrakDiterima);
      expect(AlasanAbsen.abstrakDiterima.nilai, 'abstrakDiterima');
      expect(AlasanAbsen.abstrakDiterima.perluTunggu, isFalse);
      expect(AlasanAbsen.abstrakDiterima.pesan, 'Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.');
      // Absen seminar: pesan persis kontrak.
      expect(AlasanAbsen.dari({'alasan': 'belumDaftar'}), AlasanAbsen.belumDaftar);
      expect(AlasanAbsen.belumDaftar.pesan, 'Kamu belum terdaftar di seminar ini.');
      expect(AlasanAbsen.dari({'alasan': 'belumDiterima'}), AlasanAbsen.belumDiterima);
      expect(AlasanAbsen.belumDiterima.pesan, 'Pendaftaranmu belum diterima panitia. Minta bantuan panitia di lokasi.');
      expect(AlasanAbsen.belumDiterima.perluTunggu, isFalse);
    });
  });

  group('dokumen kosong atau rusak tidak melempar', () {
    final masukan = <String, Object?>{
      'null': null,
      'teks': 'bukan peta',
      'angka': 42,
      'peta kosong': <String, dynamic>{},
      'semua kolom angka': {for (final k in _semuaKolom) k: 123},
      'semua kolom teks': {for (final k in _semuaKolom) k: 'x'},
      'semua kolom null': {for (final k in _semuaKolom) k: null},
      'semua kolom larik': {for (final k in _semuaKolom) k: [1, 'a', null, <String, dynamic>{}]},
      'semua kolom peta': {for (final k in _semuaKolom) k: {'a': 1, 'b': null}},
      // Butir larik dan peta kunci berkolom salah tipe: daftar admin membaca semua dokumen sekaligus, jadi satu dokumen yang
      // melempar menggagalkan seluruh daftarnya (A-222).
      'semua kolom larik peta': {
        for (final k in _semuaKolom)
          k: [
            {'id': 1, 'teks': 2, 'kampus': 3, 'jurusan': 4},
          ],
      },
      'isian rusak': {
        'tipe': 'isian',
        'kunci': {'jawaban': 5, 'numerik': 'x', 'toleransi': 'x'},
      },
    };

    final pembaca = <String, Object? Function(String, Object?)>{
      'ProgramBimbel': ProgramBimbel.dariMap,
      'Keanggotaan': Keanggotaan.dariMap,
      'Slot': Slot.dariMap,
      'PendaftarProgram': PendaftarProgram.dariMap,
      'Pertemuan': Pertemuan.dariMap,
      'Meet': Meet.dariMap,
      'Materi': Materi.dariMap,
      'Absen': Absen.dariMap,
      'Skor': Skor.dariMap,
      'Koreksi': Koreksi.dariMap,
      'Kampanye': Kampanye.dariMap,
      'Hadiah': Hadiah.dariMap,
      'Abstrak': Abstrak.dariMap,
      'SoalBank': SoalBank.dariMap,
      'Pengguna': (id, v) => Pengguna.dariMap(id, v is Map<String, dynamic> ? v : const {}),
    };

    for (final p in pembaca.entries) {
      for (final m in masukan.entries) {
        test('${p.key} dari ${m.key}', () {
          expect(() => p.value('id-1', m.value), returnsNormally);
        });
      }
    }

    test('pembaca tanpa id dan model bersarang', () {
      for (final m in masukan.values) {
        expect(() => Mapel.dariMap(m), returnsNormally);
        expect(() => Fase.dariMap(m), returnsNormally);
        expect(() => PengaturanPoin.dariMap(m), returnsNormally);
        expect(() => Pertanyaan.dariMap(m), returnsNormally);
        expect(() => AturanPeran.dariMap(m), returnsNormally);
        expect(() => KodeAbsen.dariMap(m), returnsNormally);
        expect(() => HasilAbsen.dariMap(m), returnsNormally);
        expect(() => DataPendaftar.dariMap(m).keMap(), returnsNormally);
        expect(() => DataPendaftar.dariMap(m).isiProfil, returnsNormally);
        expect(() => Orang.dariMap(m), returnsNormally);
        expect(() => StimulusBank.dariMap(m), returnsNormally);
        expect(() => AlasanAbsen.dari(m), returnsNormally);
      }
    });

    test('butir yang salah tipe dibaca kosong, sisanya tetap terbaca (A-222)', () {
      final p = Pengguna.dariMap('u1', {
        'nama': 'Siti Aminah',
        'minat': [
          {'kampus': 1},
          'x',
          null,
          {'kampus': 'Universitas Airlangga', 'jurusan': 'Hukum'},
        ],
      });
      expect(p.nama, 'Siti Aminah');
      expect([for (final m in p.minat) (m.kampus, m.jurusan)], [('', ''), ('', ''), ('', ''), ('Universitas Airlangga', 'Hukum')]);

      final pg = SoalBank.dariMap('s1', {
        'mapel': 'pu',
        'teks': 'Pilih satu.',
        'opsi': [
          {'id': 1, 'teks': 2},
          {'id': 'b', 'teks': 'Dua'},
        ],
      });
      expect(pg.soal.teks, 'Pilih satu.');
      expect([for (final o in pg.soal.opsi) (o.id, o.teks)], [('', ''), ('b', 'Dua')]);

      final isian = SoalBank.dariMap('s2', {
        'tipe': 'isian',
        'kunci': {
          'jawaban': ['1'],
          'numerik': true,
          'toleransi': '0,1',
        },
      });
      expect(isian.soal.kunciIsian.jawaban, ['1']);
      expect(isian.soal.kunciIsian.toleransi, 0);
    });

    test('dokumen kosong menghasilkan nilai bawaan, bukan waktu sekarang', () {
      final p = ProgramBimbel.dariMap('p', const {});
      expect(p.judul, isEmpty);
      expect(p.status, StatusProgram.draf);
      expect(p.berakhir, isNull);
      expect(p.dibuat, isNull);
      expect(p.diperbarui, isNull);
      expect(p.tokenKonkurensi, isNull);
      expect(p.aturan(PeranProgram.peserta).buka, isNull);
      expect(p.panduan(PeranProgram.peserta), isEmpty);
      expect(p.keMap()['buka'], isNull);
      expect(p.keMap()['berakhir'], isNull);

      final pert = PendaftarProgram.dariMap('u', const {});
      expect(pert.peran, PeranProgram.peserta);
      expect(pert.status, StatusPendaftar.menunggu);
      expect(pert.dibuat, isNull);
      expect(pert.kelas, isNull);

      expect(Skor.dariMap('u', null).poin, 0);
      expect(Absen.dariMap('x', null).waktu, isNull);
    });

    test('waktu dari tipe selain Timestamp: milidetik diterima, teks diabaikan', () {
      final a = Pertemuan.dariMap('A_pu_1', {'mulai': 1803862800000, 'selesai': '2027-03-01', 'absenSampai': true});
      expect(a.mulai?.millisecondsSinceEpoch, 1803862800000);
      expect(a.selesai, isNull);
      expect(a.absenSampai, isNull);
    });
  });
}

/// Gabungan semua nama kolom dokumen; dipakai untuk menguji ketahanan terhadap tipe yang salah.
const _semuaKolom = [
  'jenis', 'judul', 'deskripsi', 'status', 'uji', 'buka', 'tutup', 'kuota', 'seleksi', 'waktuAcara', 'tempat', 'pendaftaran', 'kelas', 'mapel',
  'fase', 'berakhir', 'panduan', 'poin', 'tampilNama', 'jumlahPendaftar', 'jumlahTentor', 'jumlahFasilitator', 'pertemuanDibuat',
  'rekamanDiturunkan', 'dataDihapus', 'dibuatOleh', 'dibuat', 'diperbarui', 'diperbaruiOleh', 'uid', 'email', 'programId', 'peran', 'data',
  'fotoPath', 'catatanAdmin', 'diputuskanOleh', 'diputuskanPada', 'nama', 'tentor', 'tentorUid', 'fasilitator', 'fasilitatorUid', 'mulai',
  'selesai', 'linkRekaman', 'catatan', 'absenDibuka', 'absenSampai', 'bukaKe', 'tautan', 'pertemuanId', 'url', 'path', 'tipe', 'ukuran',
  'teks', 'penulisUid', 'kelasAsal', 'kelasPertemuan', 'lintasKelas', 'waktu', 'poinDasar', 'poinBonus', 'bonusOlehUid', 'bonusPada',
  'manual', 'manualOlehUid', 'manualPada', 'poin', 'hadir', 'lintas', 'bonus', 'abstrak', 'koreksi', 'delta', 'alasan', 'olehUid',
  'ditinjauOlehUid', 'ditinjauPada', 'opsi', 'pernyataan', 'labelBs', 'kunci', 'pembahasan', 'stimulus', 'kelompok', 'tingkat',
  'penulisNama', 'ditinjauOleh', 'dipakaiDi', 'minat', 'setuju', 'isian', 's1', 'jenjang', 'pilihanMapel', 'sekolah', 'tanggalLahir',
];
