import 'package:cloud_firestore/cloud_firestore.dart';

import '../../layanan/aliran_dokumen.dart' show samaIsi;
import '../model.dart' show Json, KunciIsian, Opsi, Soal, Stimulus, TipeSoal;
import 'dasar.dart';
import 'kontrak.dart';

/// Alur penelaahan soal bank: `draf -> diajukan -> disetujui | perlu_revisi -> diajukan` (kontrak bagian 5).
enum StatusBank {
  draf(Kontrak.statusBankDraf, 'Draf'),
  diajukan(Kontrak.statusBankDiajukan, 'Diajukan'),
  perluRevisi(Kontrak.statusBankPerluRevisi, 'Perlu revisi'),
  disetujui(Kontrak.statusBankDisetujui, 'Disetujui');

  const StatusBank(this.nilai, this.label);

  /// Teks yang disimpan, mis. `perlu_revisi`.
  final String nilai;
  final String label;

  /// Status tidak dikenal dibaca sebagai draf (paling terbatas).
  static StatusBank dari(Object? v) => values.firstWhere((s) => s.nilai == v, orElse: () => draf);

  /// Penulis masih boleh mengubah atau menghapus.
  bool get bisaDiubahPenulis => this == draf || this == perluRevisi;
}

/// Bacaan pendukung soal (`stimulus`), digabung per `kelompok` saat disalin ke tryout.
class StimulusBank {
  const StimulusBank({this.judul = '', this.teks = ''});

  final String judul;
  final String teks;

  static StimulusBank? dariMap(Object? v) {
    if (v is! Map) return null;
    final m = petaDari(v);
    return StimulusBank(judul: teksDari(m['judul']), teks: teksDari(m['teks']));
  }

  Json keMap() => {'judul': judul, 'teks': teks};

  /// Untuk pratinjau soal; bacaan bank tidak punya dokumen sendiri.
  Stimulus keStimulus() => Stimulus(id: '', subtesId: '', judul: judul, teks: teks);
}

/// Jejak pemakaian butir bank di tryout.
class PemakaianBank {
  const PemakaianBank({required this.ujianId, required this.soalId});

  final String ujianId;
  final String soalId;

  factory PemakaianBank.dariMap(Object? v) {
    final m = petaDari(v);
    return PemakaianBank(ujianId: teksDari(m['ujianId']), soalId: teksDari(m['soalId']));
  }

  Json keMap() => {'ujianId': ujianId, 'soalId': soalId};
}

/// Butir `bank_soal/{id}`. Isi soal dibungkus [Soal] dari data/model.dart (`subtesId` berisi id mapel, `urutan` 0,
/// `stimulusId` null); kolom khas bank ada di sini.
class SoalBank {
  const SoalBank({
    required this.id,
    required this.soal,
    this.status = StatusBank.draf,
    this.stimulus,
    this.kelompok = '',
    this.tingkat = '',
    this.penulisUid,
    this.penulisNama = '',
    this.programId,
    this.catatanAdmin = '',
    this.ditinjauOleh,
    this.ditinjauPada,
    this.dipakaiDi = const [],
    this.dibuat,
    this.diperbarui,
  });

  final String id;

  /// Isi soal; `soal.subtesId` adalah [mapel].
  final Soal soal;
  final StatusBank status;
  final StimulusBank? stimulus;

  /// Kunci pengelompokan soal yang berbagi stimulus.
  final String kelompok;
  final String tingkat;

  /// Null setelah penulis menghapus akunnya (butir dianonimkan).
  final String? penulisUid;
  final String penulisNama;

  /// Null setelah program dihapus.
  final String? programId;
  final String catatanAdmin;
  final String? ditinjauOleh;
  final DateTime? ditinjauPada;
  final List<PemakaianBank> dipakaiDi;
  final DateTime? dibuat;
  final DateTime? diperbarui;

  String get mapel => soal.subtesId;
  TipeSoal get tipe => soal.tipe;
  bool get bisaDiubahPenulis => status.bisaDiubahPenulis;

  /// Draf buatan admin (A-173): draf tentor selalu membawa `programId`, dan penghapusan program atau akun menghapus draf,
  /// bukan melepasnya. Admin boleh menyetujui dan menghapusnya.
  bool get drafAdmin => status == StatusBank.draf && programId == null;

  /// Admin boleh menghapus soal ini, selama tidak dipakai di tryout (A-228). Draf tentor bukan urusan admin.
  bool get bisaDihapusAdmin => status != StatusBank.draf || drafAdmin;

  /// Ada tentor yang membaca catatan revisinya: soal admin dan soal impor tidak punya program, dan akun penulisnya bisa sudah
  /// dihapus.
  bool get adaTentor => penulisUid != null && programId != null;

  factory SoalBank.dariDok(DocumentSnapshot<Json> d) => SoalBank.dariMap(d.id, d.data());

  /// Membaca dokumen secara lunak. Kunci dibaca menurut `tipe` seperti `Soal.dariDok`; tipe tidak dikenal menjadi pilihan ganda.
  factory SoalBank.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final tipe = TipeSoal.dari(m['tipe']);
    final kunci = m['kunci'];
    final labelBs = daftarTeks(m['labelBs']);
    return SoalBank(
      id: id,
      soal: Soal(
        id: id,
        subtesId: teksDari(m['mapel']),
        urutan: 0,
        tipe: tipe,
        teks: teksDari(m['teks']),
        opsi: daftarDari(m['opsi'], Opsi.dariMap),
        pernyataan: daftarDari(m['pernyataan'], Opsi.dariMap),
        labelBs: labelBs.length == 2 ? labelBs : const ['Benar', 'Salah'],
        kunciPg: tipe == TipeSoal.pg && kunci is String ? kunci : null,
        kunciPgk: tipe == TipeSoal.pgk ? daftarTeks(kunci) : const [],
        kunciBs: tipe == TipeSoal.bs && kunci is Map ? {for (final e in kunci.entries) '${e.key}': e.value == true} : const {},
        kunciIsian: tipe == TipeSoal.isian ? KunciIsian.dariMap(kunci) : const KunciIsian(),
        pembahasan: teksDari(m['pembahasan']),
      ),
      status: StatusBank.dari(m['status']),
      stimulus: StimulusBank.dariMap(m['stimulus']),
      kelompok: teksDari(m['kelompok']),
      tingkat: teksDari(m['tingkat']),
      penulisUid: teksAtauNull(m['penulisUid']),
      penulisNama: teksDari(m['penulisNama']),
      programId: teksAtauNull(m['programId']),
      catatanAdmin: teksDari(m['catatanAdmin']),
      ditinjauOleh: teksAtauNull(m['ditinjauOleh']),
      ditinjauPada: waktuDari(m['ditinjauPada']),
      dipakaiDi: daftarDari(m['dipakaiDi'], PemakaianBank.dariMap),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }

  /// Lihat `Soal.semuaIsi`; di bank, bacaannya tersimpan bersama soalnya.
  List<String> get semuaIsi => [...soal.semuaIsi, if (stimulus case final s?) s.teks];

  /// Pesan galat bila isi soal belum lengkap, atau null bila siap diajukan (lihat `Soal.periksa`). Bacaan boleh tidak ada, tetapi
  /// yang ada harus berjudul dan berisi, sama dengan dialog bacaan di editor tryout.
  String? periksa() {
    if (stimulus case final s?) {
      if (s.judul.trim().isEmpty) return 'Judul bacaan masih kosong.';
      if (s.teks.trim().isEmpty) return 'Isi bacaan masih kosong. Isi, atau kosongkan juga judulnya.';
    }
    return soal.periksa();
  }

  /// Kolom isi saja (kontrak bagian 4.14): `tipe, teks, opsi, pernyataan, labelBs, kunci, pembahasan, stimulus, kelompok, tingkat`.
  /// `mapel`, `programId`, `penulisUid`, `penulisNama`, `status`, `dibuat`, dan `diperbarui` ditambahkan repo; kolom khusus admin
  /// (`catatanAdmin`, `ditinjauOleh`, `ditinjauPada`, `dipakaiDi`) tidak pernah dikirim tentor.
  Json keMap() => {
    'tipe': soal.tipe.name,
    'teks': soal.teks,
    'opsi': soal.tipe == TipeSoal.pg || soal.tipe == TipeSoal.pgk ? [for (final o in soal.opsi) o.keMap()] : <Json>[],
    'pernyataan': soal.tipe == TipeSoal.bs ? [for (final o in soal.pernyataan) o.keMap()] : <Json>[],
    'labelBs': soal.tipe == TipeSoal.bs ? soal.labelBs : <String>[],
    'kunci': soal.kunci,
    'pembahasan': soal.pembahasan,
    'stimulus': stimulus?.keMap(),
    'kelompok': kelompok,
    'tingkat': tingkat,
  };

  /// Isi kedua soal sama ([keMap]); status, catatan, dan pemakaiannya tidak dibandingkan. Pilihan ganda tanpa kunci tersimpan sebagai
  /// teks kosong, sedangkan di formulir kuncinya null.
  bool isiSama(SoalBank lain) => samaIsi(_isiBanding, lain._isiBanding);

  Json get _isiBanding => {...keMap(), if (tipe == TipeSoal.pg) 'kunci': soal.kunciPg ?? ''};
}
