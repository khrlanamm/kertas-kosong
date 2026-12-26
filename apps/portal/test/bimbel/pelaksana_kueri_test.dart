// `Query` bertanda sealed; fake kueri di bawah satu-satunya cara menguji terjemahan langkah tanpa inisialisasi Firebase.
// ignore_for_file: subtype_of_sealed_class

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/model.dart' show Json;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pelaksana_kueri.dart';
import 'package:portal/layanan/bimbel/repo_bimbel.dart' show RepoBimbel;

/// Query palsu yang mencatat setiap pemanggilan `where`, `orderBy`, dan `limit` sebagai teks. `Query` bertanda sealed,
/// tetapi tidak ada cara lain membangunnya tanpa inisialisasi Firebase; hanya dipakai di tes ini.
class _QueryPalsu implements Query<Json> {
  _QueryPalsu([this.catatan = const []]);

  final List<String> catatan;

  @override
  dynamic noSuchMethod(Invocation i) {
    final nama = i.memberName.toString().replaceAll(RegExp(r'^Symbol\("|"\)$'), '');
    final posisi = i.positionalArguments.map((a) => '$a').join(',');
    // Firestore meneruskan semua argumen bernama (yang tidak dipakai bernilai null); catat yang terisi saja.
    final terisi = {for (final e in i.namedArguments.entries) if (e.value != null) e.key.toString().replaceAll(RegExp(r'^Symbol\("|"\)$'), ''): e.value};
    final bernama = terisi.entries.map((e) => '${e.key}=${e.value}').join(',');
    return _QueryPalsu([...catatan, '$nama($posisi${bernama.isEmpty ? '' : ';$bernama'})']);
  }
}

String namaKonstanta(String id) => 'kueri${id[0].toUpperCase()}${id.substring(1)}';

/// Nilai filter contoh yang sah untuk satu entri registri.
List<Object?> nilaiContoh(KueriKlien k) => [
  for (final f in k.filter) f.endsWith(' in') ? <Object?>['terbit', 'selesai'] : 'nilai-${f.split(' ').first}',
];

void main() {
  final pelaksana = PelaksanaKueri(_FirestorePalsu());

  group('registri Kontrak.daftarKueriKlien', () {
    test('semua kueri terdaftar punya id unik dan limit positif', () {
      expect(Kontrak.daftarKueriKlien, isNotEmpty);
      expect(Kontrak.daftarKueriKlien.map((k) => k.id).toSet(), hasLength(Kontrak.daftarKueriKlien.length));
      for (final k in Kontrak.daftarKueriKlien) {
        expect(k.limit, greaterThan(0), reason: k.id);
      }
    });

    for (final k in Kontrak.daftarKueriKlien) {
      group(k.id, () {
        test('bisa dibangun menjadi langkah: filter, urutan, lalu limit dari registri', () {
          final langkah = rencanaKueri(k, nilai: nilaiContoh(k));
          expect(langkah, hasLength(k.filter.length + k.urutan.length + 1));
          expect(langkah.whereType<LangkahFilter>(), hasLength(k.filter.length));
          expect(langkah.whereType<LangkahUrut>(), hasLength(k.urutan.length));
          expect(langkah.last, LangkahBatas(k.limit));
          // Urutan langkah: semua filter dulu, lalu urutan, limit di ujung.
          final jenis = langkah.map((l) => l.runtimeType).toList();
          expect(jenis, [...List.filled(k.filter.length, LangkahFilter), ...List.filled(k.urutan.length, LangkahUrut), LangkahBatas]);
        });

        test('filter dan urutan sama dengan teks registri', () {
          final langkah = rencanaKueri(k, nilai: nilaiContoh(k));
          final nilai = nilaiContoh(k);
          for (var i = 0; i < k.filter.length; i++) {
            final bagian = k.filter[i].split(' ');
            expect(langkah[i], LangkahFilter(bagian[0], bagian[1], nilai[i]));
          }
          for (var i = 0; i < k.urutan.length; i++) {
            final bagian = k.urutan[i].split(' ');
            expect(langkah[k.filter.length + i], LangkahUrut(bagian[0], menurun: bagian[1] == 'desc'));
          }
        });

        test('diterapkan ke Query: where, orderBy, limit sesuai registri', () {
          final langkah = rencanaKueri(k, nilai: nilaiContoh(k));
          final hasil = pelaksana.terapkan(_QueryPalsu(), langkah) as _QueryPalsu;
          final nilai = nilaiContoh(k);
          final harapan = <String>[
            for (var i = 0; i < k.filter.length; i++)
              switch (k.filter[i].split(' ')[1]) {
                '==' => 'where(${k.filter[i].split(' ')[0]};isEqualTo=${nilai[i]})',
                'in' => 'where(${k.filter[i].split(' ')[0]};whereIn=${nilai[i]})',
                final o => throw StateError('operator $o belum diuji'),
              },
            for (final u in k.urutan) 'orderBy(${u.split(' ')[0]};descending=${u.endsWith(' desc')})',
            'limit(${k.limit})',
          ];
          expect(hasil.catatan, harapan);
        });

        test('jalur diisi dari parameter dan tidak menyisakan placeholder', () {
          final jalur = jalurKueri(k, {'pid': 'prog-uji-2027'});
          expect(jalur, isNot(contains('{')));
          expect(jalur, k.jalur.replaceAll('{pid}', 'prog-uji-2027'));
          // Segmen jalur koleksi selalu ganjil (koleksi/dokumen/koleksi...): jalur valid untuk collection().
          expect('/'.allMatches(jalur).length % 2, 0);
        });

        test('menolak jumlah nilai filter yang salah', () {
          expect(() => rencanaKueri(k, nilai: [...nilaiContoh(k), 'lebih']), throwsArgumentError);
          if (k.filter.isNotEmpty) expect(() => rencanaKueri(k), throwsArgumentError);
        });

        test('repo_bimbel.dart atau repo_sertifikat.dart memakai entri ini', () {
          final sumber = [
            for (final f in ['repo_bimbel.dart', 'repo_sertifikat.dart']) File('lib/layanan/bimbel/$f').readAsStringSync(),
          ].join('\n');
          expect(sumber, contains('Kontrak.${namaKonstanta(k.id)}'), reason: 'tiap kueri registri harus punya jalur baca di RepoBimbel atau RepoSertifikat');
        });
      });
    }

    test('nama konstanta turunan id memang ada di daftar', () {
      final nama = Kontrak.daftarKueriKlien.map((k) => namaKonstanta(k.id)).toSet();
      final sumber = File('lib/data/bimbel/kontrak.dart').readAsStringSync();
      for (final n in nama) {
        expect(sumber, contains('static const KueriKlien $n ='));
      }
    });
  });

  group('rencanaKueri', () {
    test('operator in butuh daftar 1..30 nilai', () {
      expect(() => rencanaKueri(Kontrak.kueriProgramTerbit, nilai: ['terbit']), throwsArgumentError);
      expect(() => rencanaKueri(Kontrak.kueriProgramTerbit, nilai: [<Object?>[]]), throwsArgumentError);
      expect(() => rencanaKueri(Kontrak.kueriProgramTerbit, nilai: [List<Object?>.generate(31, (i) => '$i')]), throwsArgumentError);
      expect(rencanaKueri(Kontrak.kueriProgramTerbit, nilai: [<Object?>['terbit', 'selesai']]).first, const LangkahFilter('status', 'in', ['terbit', 'selesai']));
    });

    test('nilai filter null ditolak', () {
      expect(() => rencanaKueri(Kontrak.kueriAbsenSaya, nilai: [null]), throwsArgumentError);
    });

    test('kueri tanpa limit ditolak', () {
      const tanpaLimit = (id: 'x', jalur: 'program', filter: <String>[], urutan: <String>[], limit: 0, indeks: '');
      expect(() => rencanaKueri(tanpaLimit), throwsArgumentError);
    });

    test('bentuk filter atau urutan rusak ditolak', () {
      const rusak = (id: 'x', jalur: 'program', filter: ['uid'], urutan: <String>[], limit: 5, indeks: '');
      expect(() => rencanaKueri(rusak, nilai: ['u']), throwsArgumentError);
      const operatorAsing = (id: 'x', jalur: 'program', filter: ['uid LIKE'], urutan: <String>[], limit: 5, indeks: '');
      expect(() => rencanaKueri(operatorAsing, nilai: ['u']), throwsArgumentError);
      const urutRusak = (id: 'x', jalur: 'program', filter: <String>[], urutan: ['poin naik'], limit: 5, indeks: '');
      expect(() => rencanaKueri(urutRusak), throwsArgumentError);
    });

    test('arah urutan yang hilang dibaca asc', () {
      const k = (id: 'x', jalur: 'program', filter: <String>[], urutan: ['poin'], limit: 5, indeks: '');
      expect(rencanaKueri(k).first, const LangkahUrut('poin'));
    });

    test('operator lain diterjemahkan ke argumen Firestore yang sepadan', () {
      final hasil = pelaksana.terapkan(_QueryPalsu(), const [
        LangkahFilter('a', '!=', 1),
        LangkahFilter('b', '<', 2),
        LangkahFilter('c', '<=', 3),
        LangkahFilter('d', '>', 4),
        LangkahFilter('e', '>=', 5),
        LangkahFilter('f', 'array-contains', 6),
      ]) as _QueryPalsu;
      expect(hasil.catatan, [
        'where(a;isNotEqualTo=1)',
        'where(b;isLessThan=2)',
        'where(c;isLessThanOrEqualTo=3)',
        'where(d;isGreaterThan=4)',
        'where(e;isGreaterThanOrEqualTo=5)',
        'where(f;arrayContains=6)',
      ]);
    });
  });

  group('jalurKueri', () {
    test('mengisi placeholder', () {
      expect(jalurKueri(Kontrak.kueriAbsenSaya, {'pid': 'p1'}), 'program/p1/absen');
      expect(jalurKueri(Kontrak.kueriProgramAdmin), 'program');
      expect(jalurKueri(Kontrak.kueriBankSoalSemua), 'bank_soal');
    });

    test('parameter hilang adalah kesalahan pemrograman', () {
      expect(() => jalurKueri(Kontrak.kueriAbsenSaya), throwsArgumentError);
      expect(() => jalurKueri(Kontrak.kueriAbsenSaya, {'uid': 'x'}), throwsArgumentError);
    });

    test('id dari alamat URL tidak boleh menyisipkan jalur lain', () {
      for (final jahat in ['../x', 'a/b', 'program/abc', '..', '', ' ', 'a b', '__x__', '.', 'p%2Fq', 'a\nb']) {
        expect(
          () => jalurKueri(Kontrak.kueriAbsenSaya, {'pid': jahat}),
          throwsA(isA<GalatBimbel>().having((g) => g.kode, 'kode', 'invalid-argument')),
          reason: 'id "$jahat" harus ditolak',
        );
      }
    });

    test('id sah diterima', () {
      for (final id in ['prog-uji-2027', 'abc123', 'a_b-c', 'Xy9', 'uji-prog-uji-2027-7']) {
        expect(jalurKueri(Kontrak.kueriPertemuanProgram, {'pid': id}), 'program/$id/pertemuan');
      }
    });
  });

  group('pendaftar admin dibaca dua kueri (temuan 23)', () {
    test('aktif: status in [menunggu, diterima] dibatasi 3000; ditolak: status == ditolak dibatasi 300; tanpa orderBy', () {
      expect(RepoBimbel.statusPendaftarAktif, ['menunggu', 'diterima'], reason: 'sama dengan status yang dihitung kuota (kontrak bagian 3)');
      expect(rencanaKueri(Kontrak.kueriPendaftarAktif, nilai: [RepoBimbel.statusPendaftarAktif]), const [
        LangkahFilter('status', 'in', ['menunggu', 'diterima']),
        LangkahBatas(3000),
      ]);
      expect(rencanaKueri(Kontrak.kueriPendaftarDitolak, nilai: [Kontrak.statusPendaftarDitolak]), const [LangkahFilter('status', '==', 'ditolak'), LangkahBatas(300)]);
      // orderBy bersama where menuntut indeks komposit baru; kedua kueri memakai indeks otomatis satu bidang.
      expect(Kontrak.kueriPendaftarAktif.urutan, isEmpty);
      expect(Kontrak.kueriPendaftarDitolak.urutan, isEmpty);
      expect(Kontrak.kueriPendaftarAktif.indeks, isEmpty);
      expect(Kontrak.kueriPendaftarDitolak.indeks, isEmpty);
    });

    test('batas aktif cukup untuk kuota maksimum tiga peran dan seminar tanpa batas kuota (A-212); kueri tunggal lama sudah tidak ada', () {
      expect(Kontrak.kueriPendaftarAktif.limit, Kontrak.batasPendaftarAktifMaks);
      expect(Kontrak.batasPendaftarAktifMaks, greaterThanOrEqualTo(3 * Kontrak.batasKuotaMaks));
      expect(Kontrak.daftarKueriKlien.map((k) => k.id), isNot(contains('pendaftarProgram')));
      final sumber = File('lib/layanan/bimbel/repo_bimbel.dart').readAsStringSync();
      expect(sumber, isNot(contains('kueriPendaftarProgram')));
    });
  });

  group('berkas pelaksana', () {
    test('hanya pelaksana_kueri.dart yang memanggil .where( dan .orderBy( di lib/layanan/bimbel dan lib/data/bimbel', () {
      final pola = RegExp('\\.(where\\(\\s*[\'"]|orderBy\\()');
      for (final folder in ['lib/layanan/bimbel', 'lib/data/bimbel']) {
        for (final f in Directory(folder).listSync().whereType<File>().where((f) => f.path.endsWith('.dart'))) {
          if (f.path.endsWith('pelaksana_kueri.dart')) continue;
          final tanpaKomentar = f.readAsStringSync().split('\n').where((b) => !b.trimLeft().startsWith('//')).join('\n');
          expect(pola.hasMatch(tanpaKomentar), isFalse, reason: f.path);
        }
      }
    });
  });
}

/// Pelaksana hanya memakai `collection(...)` untuk `koleksi`, yang tidak dipanggil di tes ini.
class _FirestorePalsu implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
