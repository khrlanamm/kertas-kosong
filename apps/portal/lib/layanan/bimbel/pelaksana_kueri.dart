import 'package:cloud_firestore/cloud_firestore.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/model.dart' show Json;
import '../aliran_dokumen.dart';
import 'galat_bimbel.dart';

// SATU-SATUNYA tempat pemanggilan Firestore `.where(` dan `.orderBy(` fitur bimbel. Semua kueri klien berasal dari registri
// `KueriKlien` di kontrak.dart (docs/program-bimbel.md bagian 11); tes paritas memindai kode Dart agar tidak ada kueri di luar
// berkas ini. Registri menetapkan koleksi, filter, urutan, dan `limit`; pelaksana ini hanya menerjemahkannya dan MEMAKSA limit.

/// Satu langkah kueri hasil terjemahan [KueriKlien]. Murni (tidak menyentuh Firestore) sehingga bisa diuji tanpa emulator.
sealed class LangkahKueri {
  const LangkahKueri();
}

/// `kolom operator nilai`, mis. `pertemuanId == A_pu_1` atau `status in [terbit, selesai]`.
class LangkahFilter extends LangkahKueri {
  const LangkahFilter(this.kolom, this.operator, this.nilai);

  final String kolom;

  /// `==`, `!=`, `<`, `<=`, `>`, `>=`, `in`, atau `array-contains`.
  final String operator;
  final Object? nilai;

  @override
  bool operator ==(Object other) => other is LangkahFilter && other.kolom == kolom && other.operator == operator && _samaNilai(other.nilai, nilai);

  @override
  int get hashCode => Object.hash(kolom, operator, nilai is List ? Object.hashAll(nilai as List) : nilai);

  @override
  String toString() => 'filter($kolom $operator $nilai)';
}

/// Urutan `kolom asc|desc`.
class LangkahUrut extends LangkahKueri {
  const LangkahUrut(this.kolom, {this.menurun = false});

  final String kolom;
  final bool menurun;

  @override
  bool operator ==(Object other) => other is LangkahUrut && other.kolom == kolom && other.menurun == menurun;

  @override
  int get hashCode => Object.hash(kolom, menurun);

  @override
  String toString() => 'urut($kolom ${menurun ? 'desc' : 'asc'})';
}

/// `limit(n)`; selalu langkah terakhir.
class LangkahBatas extends LangkahKueri {
  const LangkahBatas(this.limit);

  final int limit;

  @override
  bool operator ==(Object other) => other is LangkahBatas && other.limit == limit;

  @override
  int get hashCode => limit.hashCode;

  @override
  String toString() => 'batas($limit)';
}

bool _samaNilai(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
  return a == b;
}

const List<String> _operatorSah = ['==', '!=', '<', '<=', '>', '>=', 'in', 'array-contains'];

/// Pecah `kolom op` dari registri menjadi (kolom, operator). Melempar [ArgumentError] bila bentuknya salah.
({String kolom, String operator}) uraiFilter(String teks) {
  final bagian = teks.trim().split(RegExp(r'\s+'));
  if (bagian.length != 2 || !_operatorSah.contains(bagian[1])) {
    throw ArgumentError.value(teks, 'filter', 'Bentuk harus "kolom operator" dengan operator yang dikenal.');
  }
  return (kolom: bagian[0], operator: bagian[1]);
}

/// Pecah `kolom asc|desc` dari registri. Arah yang hilang dibaca `asc`.
({String kolom, bool menurun}) uraiUrutan(String teks) {
  final bagian = teks.trim().split(RegExp(r'\s+'));
  if (bagian.isEmpty || bagian.length > 2 || bagian[0].isEmpty || (bagian.length == 2 && bagian[1] != 'asc' && bagian[1] != 'desc')) {
    throw ArgumentError.value(teks, 'urutan', 'Bentuk harus "kolom asc|desc".');
  }
  return (kolom: bagian[0], menurun: bagian.length == 2 && bagian[1] == 'desc');
}

/// Terjemahkan [kueri] menjadi daftar langkah: semua filter (dengan [nilai] menurut urutan registri), semua urutan, lalu
/// `limit` dari registri. [nilai] harus sebanyak filter. Operator `in` butuh daftar tak kosong (maks. 30 nilai).
/// Melempar [ArgumentError] bila jumlah atau bentuk nilai tidak cocok (kesalahan pemrograman, bukan galat pengguna).
List<LangkahKueri> rencanaKueri(KueriKlien kueri, {List<Object?> nilai = const []}) {
  if (nilai.length != kueri.filter.length) {
    throw ArgumentError('Kueri ${kueri.id} butuh ${kueri.filter.length} nilai filter, diberi ${nilai.length}.');
  }
  if (kueri.limit <= 0) throw ArgumentError('Kueri ${kueri.id} tanpa limit.');
  final langkah = <LangkahKueri>[];
  for (var i = 0; i < kueri.filter.length; i++) {
    final f = uraiFilter(kueri.filter[i]);
    final v = nilai[i];
    if (v == null) throw ArgumentError('Kueri ${kueri.id}: nilai filter ${f.kolom} tidak boleh null.');
    if (f.operator == 'in' && (v is! List || v.isEmpty || v.length > 30)) {
      throw ArgumentError('Kueri ${kueri.id}: filter in butuh daftar 1..30 nilai.');
    }
    langkah.add(LangkahFilter(f.kolom, f.operator, v));
  }
  for (final u in kueri.urutan) {
    final o = uraiUrutan(u);
    langkah.add(LangkahUrut(o.kolom, menurun: o.menurun));
  }
  langkah.add(LangkahBatas(kueri.limit));
  return langkah;
}

final RegExp _polaPlaceholder = RegExp(r'\{(\w+)\}');
final RegExp _polaIdAman = RegExp(Kontrak.polaIdDokumenAman);

/// Isi `{pid}` dan placeholder lain di jalur registri dengan [parameter]. Setiap nilai harus id dokumen aman
/// (`Kontrak.polaIdDokumenAman`): id dari alamat URL tidak boleh menyisipkan `/` atau `..` ke jalur. Galat bentuk
/// (placeholder tanpa nilai) melempar [ArgumentError]; nilai tidak aman melempar [GalatBimbel].
String jalurKueri(KueriKlien kueri, [Map<String, String> parameter = const {}]) => isiJalur(kueri.jalur, parameter);

/// Isi placeholder `{nama}` di [jalur] (juga untuk jalur dokumen).
String isiJalur(String jalur, [Map<String, String> parameter = const {}]) {
  return jalur.replaceAllMapped(_polaPlaceholder, (m) {
    final nilai = parameter[m.group(1)];
    if (nilai == null) throw ArgumentError('Jalur $jalur butuh parameter ${m.group(1)}.');
    if (!_polaIdAman.hasMatch(nilai)) {
      throw const GalatBimbel(kode: 'invalid-argument', pesan: 'Alamat tidak sah.');
    }
    return nilai;
  });
}

/// Membangun dan menjalankan kueri klien dari registri [KueriKlien]. Satu-satunya pemanggil `.where(` dan `.orderBy(`.
class PelaksanaKueri {
  PelaksanaKueri(this._db);

  final FirebaseFirestore _db;

  /// Koleksi pada [jalur] (boleh berisi placeholder yang diisi [parameter]).
  CollectionReference<Json> koleksi(String jalur, [Map<String, String> parameter = const {}]) => _db.collection(isiJalur(jalur, parameter));

  /// Dokumen `{jalurKoleksi}/{id}`; [id] harus id dokumen aman.
  DocumentReference<Json> dokumen(String jalurKoleksi, String id, [Map<String, String> parameter = const {}]) =>
      koleksi(jalurKoleksi, parameter).doc(isiJalur('{id}', {'id': id}));

  /// Bangun [Query] dari [kueri]: jalur diisi [parameter] (mis. `{'pid': pid}`), filter diisi [nilai], limit dari registri.
  Query<Json> bangun(KueriKlien kueri, {Map<String, String> parameter = const {}, List<Object?> nilai = const []}) {
    final langkah = rencanaKueri(kueri, nilai: nilai);
    return terapkan(koleksi(kueri.jalur, parameter), langkah);
  }

  /// Terapkan [langkah] ke [dasar] satu per satu.
  Query<Json> terapkan(Query<Json> dasar, List<LangkahKueri> langkah) {
    var q = dasar;
    for (final l in langkah) {
      q = switch (l) {
        LangkahFilter() => _filter(q, l),
        LangkahUrut() => q.orderBy(l.kolom, descending: l.menurun),
        LangkahBatas() => q.limit(l.limit),
      };
    }
    return q;
  }

  Query<Json> _filter(Query<Json> q, LangkahFilter l) {
    final v = l.nilai;
    return switch (l.operator) {
      '==' => q.where(l.kolom, isEqualTo: v),
      '!=' => q.where(l.kolom, isNotEqualTo: v),
      '<' => q.where(l.kolom, isLessThan: v),
      '<=' => q.where(l.kolom, isLessThanOrEqualTo: v),
      '>' => q.where(l.kolom, isGreaterThan: v),
      '>=' => q.where(l.kolom, isGreaterThanOrEqualTo: v),
      'in' => q.where(l.kolom, whereIn: v as List<Object?>),
      'array-contains' => q.where(l.kolom, arrayContains: v),
      _ => throw ArgumentError.value(l.operator, 'operator'),
    };
  }

  /// Pantau hasil [kueri]; tiap dokumen diubah dengan [ubah]. Galat Firestore diteruskan apa adanya ke stream.
  Stream<List<T>> pantau<T>(
    KueriKlien kueri,
    T Function(QueryDocumentSnapshot<Json> dok) ubah, {
    Map<String, String> parameter = const {},
    List<Object?> nilai = const [],
  }) => pantauKueri(bangun(kueri, parameter: parameter, nilai: nilai)).map((s) => [for (final d in s.docs) ubah(d)]);

  /// Ambil hasil kueri collection group [kueri] satu kali: `kueri.jalur` adalah id koleksi (mis. `pendaftar`), bukan jalur.
  /// Hanya untuk entri registri yang ditandai collection group (`pendaftarSemuaAdmin`).
  Future<List<T>> ambilGrup<T>(KueriKlien kueri, T Function(QueryDocumentSnapshot<Json> dok) ubah, {List<Object?> nilai = const []}) async {
    final s = await terapkan(_db.collectionGroup(isiJalur(kueri.jalur, const {})), rencanaKueri(kueri, nilai: nilai)).get();
    return [for (final d in dokumenServer(s)) ubah(d)];
  }

  /// Ambil hasil [kueri] satu kali.
  Future<List<T>> ambil<T>(
    KueriKlien kueri,
    T Function(QueryDocumentSnapshot<Json> dok) ubah, {
    Map<String, String> parameter = const {},
    List<Object?> nilai = const [],
  }) async {
    final s = await bangun(kueri, parameter: parameter, nilai: nilai).get();
    return [for (final d in dokumenServer(s)) ubah(d)];
  }
}
