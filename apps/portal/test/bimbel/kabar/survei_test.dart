import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/model.dart' show JenisProgram;
import 'package:portal/halaman/bimbel/admin/kabar/susunan_kabar.dart';
import 'package:portal/halaman/bimbel/admin/kabar/templat_survei.dart';
import 'package:portal/layanan/bimbel/hasil_fungsi.dart';
import 'package:portal/util/bimbel/kabar.dart' show galatFormulirEditor;

// Survei kabar: opsi Skala 1-5, templat survei (harus lolos batas server `Kontrak.batasKabar*`), dan ringkasan pilihan di
// hasil formulir.

final _id = RegExp(r'^[a-z0-9]{1,12}$');

JawabanHasilKabar _jawaban(String uid, Map<String, IsianKabar> isian) => JawabanHasilKabar(uid: uid, nama: uid, peran: 'peserta', isian: isian);

void main() {
  group('Skala 1-5', () {
    test('lima opsi berid tetap dengan label 1 sampai 5', () {
      expect(opsiSkala5.map((o) => o.id), ['skala1', 'skala2', 'skala3', 'skala4', 'skala5']);
      expect(opsiSkala5.map((o) => o.label), ['1 - Sangat kurang', '2 - Kurang', '3 - Cukup', '4 - Baik', '5 - Sangat baik']);
      expect(opsiSkala5.every((o) => _id.hasMatch(o.id) && o.label.length <= Kontrak.batasKabarOpsiLabelMaks), isTrue);
    });

    test('jadikanSkala5 mengubah pertanyaan apa pun menjadi pilihan tunggal berskala', () {
      const teks = PertanyaanKabar(id: 'p1', label: 'Nilai', jenis: JenisPertanyaan.teks, wajib: true, maks: 500);
      final s = jadikanSkala5(teks);
      expect(s.jenis, JenisPertanyaan.pilihan);
      expect(s.banyak, isFalse);
      expect(s.maks, isNull);
      expect(s.opsi, opsiSkala5);
      expect(s.label, 'Nilai');
      expect(s.wajib, isTrue);
      final ganda = jadikanSkala5(const PertanyaanKabar(id: 'p2', jenis: JenisPertanyaan.pilihan, banyak: true, opsi: opsiYaTidak));
      expect(ganda.banyak, isFalse);
      expect(nilaiSkala5(ganda), {'skala1': 1, 'skala2': 2, 'skala3': 3, 'skala4': 4, 'skala5': 5});
    });

    test('nilaiSkala5 mengenali opsi menurut id, bukan label', () {
      final ubahLabel = jadikanSkala5(const PertanyaanKabar(id: 'q')).salin(opsi: [for (final o in opsiSkala5) OpsiKabar(id: o.id, label: 'Nilai ${o.id}')]);
      expect(nilaiSkala5(ubahLabel), isNotNull);
      expect(nilaiSkala5(ubahLabel.salin(banyak: true)), isNull);
      expect(nilaiSkala5(ubahLabel.salin(opsi: [...opsiSkala5, const OpsiKabar(id: 'o1', label: 'Tidak tahu')])), isNull);
      expect(nilaiSkala5(ubahLabel.salin(opsi: opsiSkala5.reversed.toList())), isNull);
      expect(nilaiSkala5(const PertanyaanKabar(id: 'q', jenis: JenisPertanyaan.pilihan, opsi: opsiYaTidak)), isNull);
    });
  });

  group('templat survei', () {
    test('bimbel menawarkan survei peserta dan tim pengajar; seminar hanya survei seminar', () {
      expect(templatSurveiUntuk(JenisProgram.bimbel).map((t) => t.nama), ['Survei peserta bimbel', 'Survei tim pengajar bimbel']);
      expect(templatSurveiUntuk(JenisProgram.seminar).map((t) => t.nama), ['Survei seminar']);
    });

    for (final t in semuaTemplatSurvei) {
      test('${t.nama}: lolos batas server, popup, dan syarat sertifikat menyala', () {
        expect(t.judul.trim().length, inInclusiveRange(Kontrak.batasKabarJudulMin, Kontrak.batasKabarJudulMaks));
        expect(t.isi.length, lessThanOrEqualTo(Kontrak.batasKabarIsiMaks));
        expect(t.popup, isTrue);
        expect(t.syaratSertifikat, isTrue);
        final f = formulirKirim(t.pertanyaan, syaratSertifikat: t.syaratSertifikat);
        expect(galatFormulirEditor(f), isEmpty);
        expect(f.pertanyaan.length, inInclusiveRange(1, Kontrak.batasKabarPertanyaanMaks));
        // Label tidak berubah saat dipangkas (yang tersimpan sama dengan yang tertulis di templat).
        expect(f.pertanyaan.map((p) => p.label), t.pertanyaan.map((p) => p.label));
        final ids = t.pertanyaan.map((p) => p.id).toList();
        expect(ids.toSet(), hasLength(ids.length), reason: 'id pertanyaan unik');
        for (final p in t.pertanyaan) {
          expect(_id.hasMatch(p.id), isTrue, reason: 'id ${p.id}');
          expect(p.opsi.every((o) => _id.hasMatch(o.id)), isTrue, reason: 'id opsi ${p.id}');
          if (p.jenis == JenisPertanyaan.pilihan) expect(p.banyak, isFalse, reason: '${p.id} pilihan tunggal');
        }
        expect(t.pertanyaan.first.wajib, isTrue, reason: 'penilaian keseluruhan wajib');
        expect(nilaiSkala5(t.pertanyaan.first), isNotNull, reason: 'penilaian keseluruhan Skala 1-5');
        expect(t.pertanyaan.where((p) => p.jenis == JenisPertanyaan.teks).every((p) => !p.wajib), isTrue, reason: 'isian teks opsional');
        expect(t.pertanyaan.any((p) => p.jenis == JenisPertanyaan.berkas), isFalse);
        expect(t.peran, isNotEmpty);
        expect(t.peran.every(Kontrak.daftarPeran.contains), isTrue);
        expect(galatSasaranKabar(SasaranKabar(peran: t.peran)), isNull);
        if (t.jenisProgram == JenisProgram.seminar) expect(t.peran, [Kontrak.peranPeserta], reason: 'seminar hanya punya peserta');
      });
    }

    test('sasaran: peserta bimbel, tentor dan fasilitator, peserta seminar', () {
      final peran = {for (final t in semuaTemplatSurvei) t.nama: t.peran};
      expect(peran['Survei peserta bimbel'], [Kontrak.peranPeserta]);
      expect(peran['Survei tim pengajar bimbel'], [Kontrak.peranTentor, Kontrak.peranFasilitator]);
      expect(peran['Survei seminar'], [Kontrak.peranPeserta]);
    });
  });

  group('ringkasan pilihan hasil', () {
    final skala = jadikanSkala5(const PertanyaanKabar(id: 'puas', label: 'Puas?', wajib: true));
    const rekomen = PertanyaanKabar(id: 'rekomen', label: 'Rekomendasi?', jenis: JenisPertanyaan.pilihan, opsi: opsiYaMungkinTidak);
    const minat = PertanyaanKabar(id: 'minat', label: 'Minat', jenis: JenisPertanyaan.pilihan, banyak: true, opsi: opsiYaTidak);
    const saran = PertanyaanKabar(id: 'saran', label: 'Saran', maks: 300);
    final formulir = FormulirKabar(pertanyaan: [skala, rekomen, minat, saran]);

    test('pilihan ganda: tiap opsi dihitung, jumlahnya banyak orang yang menjawab, tanpa rata-rata (A-218)', () {
      const f = FormulirKabar(
        pertanyaan: [
          PertanyaanKabar(
            id: 'minat',
            label: 'Minat',
            jenis: JenisPertanyaan.pilihan,
            banyak: true,
            opsi: [OpsiKabar(id: 'a', label: 'A'), OpsiKabar(id: 'b', label: 'B'), OpsiKabar(id: 'c', label: 'C')],
          ),
        ],
      );
      final h = HasilKabar(
        jawaban: [
          _jawaban('a', {'minat': const IsianKabar.pilihan(['a', 'b'])}),
          _jawaban('b', {'minat': const IsianKabar.pilihan(['a'])}),
          _jawaban('c', {'minat': const IsianKabar.pilihan(['b', 'c'])}),
          _jawaban('d', const {}),
        ],
      );
      final r = ringkasanPilihanKabar(f, h).single;
      expect(r.jumlah, 3);
      expect(r.hitungan.map((x) => x.jumlah), [2, 2, 1]);
      expect(r.rataRata, isNull);
    });

    test('hanya pertanyaan pilihan; hitungan per opsi, jumlah penjawab, dan rata-rata skala', () {
      final h = HasilKabar(
        jumlahJawaban: 4,
        jawaban: [
          _jawaban('a', {'puas': const IsianKabar.pilihan(['skala5']), 'rekomen': const IsianKabar.pilihan(['ya'])}),
          _jawaban('b', {'puas': const IsianKabar.pilihan(['skala4']), 'rekomen': const IsianKabar.pilihan(['ya'])}),
          _jawaban('c', {'puas': const IsianKabar.pilihan(['skala4']), 'saran': const IsianKabar.teks('Lanjut')}),
          // Opsi tak dikenal dan pilihan kosong tidak dihitung.
          _jawaban('d', {'puas': const IsianKabar.pilihan([]), 'rekomen': const IsianKabar.pilihan(['hilang'])}),
        ],
      );
      final r = ringkasanPilihanKabar(formulir, h);
      expect(r.map((x) => x.pertanyaan.id), ['puas', 'rekomen', 'minat']);
      expect(r[0].hitungan.map((x) => x.jumlah), [0, 0, 0, 2, 1]);
      expect(r[0].jumlah, 3);
      expect(r[0].rataRata, closeTo(13 / 3, 1e-9));
      expect(teksRataRataSkala(r[0].rataRata!, r[0].jumlah), 'Rata-rata 4,3 dari 5 (3 jawaban)');
      expect(r[1].hitungan.map((x) => (x.opsi.label, x.jumlah)), [('Ya', 2), ('Mungkin', 0), ('Tidak', 0)]);
      expect(r[1].jumlah, 2);
      expect(r[1].rataRata, isNull);
    });

    test('belum ada jawaban: hitungan nol, tanpa rata-rata', () {
      final r = ringkasanPilihanKabar(formulir, const HasilKabar());
      expect(r[0].jumlah, 0);
      expect(r[0].rataRata, isNull);
      expect(r[0].hitungan.every((x) => x.jumlah == 0), isTrue);
    });

    test('persen dan rata-rata bulat satu angka desimal', () {
      expect(teksPersen(1, 3), '33%');
      expect(teksPersen(2, 3), '67%');
      expect(teksPersen(0, 0), '0%');
      expect(teksRataRataSkala(5, 27), 'Rata-rata 5,0 dari 5 (27 jawaban)');
      expect(teksRataRataSkala(4.66, 4), 'Rata-rata 4,7 dari 5 (4 jawaban)');
    });
  });
}
