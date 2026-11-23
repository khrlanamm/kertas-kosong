import 'package:cloud_firestore/cloud_firestore.dart';

import '../model.dart' show Json;

/// Pembantu kecil untuk membaca dokumen program bimbel secara lunak: tipe yang salah atau kolom yang hilang
/// tidak pernah melempar, hasilnya nilai bawaan. Tanggal yang hilang atau rusak menjadi null, bukan waktu sekarang.

/// Teks, atau [bawaan] bila bukan teks.
String teksDari(Object? v, [String bawaan = '']) => v is String ? v : bawaan;

/// Teks tak kosong, atau null.
String? teksAtauNull(Object? v) => v is String && v.isNotEmpty ? v : null;

/// Bilangan bulat dari angka Firestore atau JSON (double dibulatkan), atau [bawaan].
int intDari(Object? v, [int bawaan = 0]) => v is num && v.isFinite ? v.round() : bawaan;

int? intAtauNull(Object? v) => v is num && v.isFinite ? v.round() : null;

bool boolDari(Object? v, [bool bawaan = false]) => v is bool ? v : bawaan;

/// Waktu dari `Timestamp` (dokumen), `DateTime`, atau milidetik (keluaran callable). Selain itu null.
DateTime? waktuDari(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is num && v.isFinite) return DateTime.fromMillisecondsSinceEpoch(v.round());
  return null;
}

Timestamp? keTimestamp(DateTime? t) => t == null ? null : Timestamp.fromDate(t);

int? keMs(DateTime? t) => t?.millisecondsSinceEpoch;

/// Isi larik yang berupa teks saja; elemen lain dibuang.
List<String> daftarTeks(Object? v) => v is List ? [for (final e in v) if (e is String) e] : <String>[];

/// Ubah tiap elemen larik. Bukan larik menjadi daftar kosong.
List<T> daftarDari<T>(Object? v, T Function(Object? e) ubah) => v is List ? [for (final e in v) ubah(e)] : <T>[];

/// Peta berkunci teks, atau peta kosong.
Json petaDari(Object? v) => v is Map ? {for (final e in v.entries) '${e.key}': e.value} : <String, dynamic>{};

/// Peta teks ke teks; nilai bukan teks dibuang.
Map<String, String> petaTeks(Object? v) => {
  for (final e in petaDari(v).entries)
    if (e.value is String) e.key: e.value as String,
};
