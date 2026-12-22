import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_program.dart' show Mapel, PeranProgram, ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show authProvider;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/editor_konten.dart' show PemilihGambar;

// Provider khusus layar bank soal. Semua bergantung pada `repoBimbelProvider` sehingga bisa diganti fake di tes.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Butir milik akun yang sedang masuk (tentor), terbaru dulu. Kosong bila belum masuk.
final bankSoalSayaProvider = StreamProvider<List<SoalBank>>((ref) async* {
  final user = await ref.watch(authProvider.future);
  if (user == null) {
    yield const <SoalBank>[];
    return;
  }
  yield* ref.watch(repoBimbelProvider).pantauBankSoalSaya(user.uid);
}, retry: _tanpaUlang);

/// Semua butir (admin), terbaru dulu, paling banyak 300. Dilepas saat layarnya ditutup dan dibangun ulang saat akun berganti.
final bankSoalSemuaProvider = StreamProvider.autoDispose<List<SoalBank>>(
  (ref) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauBankSoalSemua()),
  retry: _tanpaUlang,
);

/// Satu butir menurut id (admin), untuk butir lama di luar [bankSoalSemuaProvider].
final bankSoalSatuProvider = StreamProvider.autoDispose.family<SoalBank?, String>(
  (ref, id) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauBankSoalSatu(id)),
  retry: _tanpaUlang,
);

/// Saringan antrean admin. [status] null berarti semua status; [mapel] null berarti semua mapel.
class SaringanBank {
  const SaringanBank({this.status, this.mapel});

  final StatusBank? status;
  final String? mapel;

  @override
  bool operator ==(Object other) => other is SaringanBank && other.status == status && other.mapel == mapel;

  @override
  int get hashCode => Object.hash(status, mapel);
}

/// Daftar antrean admin menurut [SaringanBank]. Memakai kueri registri yang cocok: status saja, mapel dan status, atau semua.
/// Mapel tanpa status (tab Semua) disaring di klien karena registri tidak punya kueri itu.
///
/// `autoDispose`: tiap kombinasi saringan punya pendengar sendiri, jadi pendengar kombinasi yang sudah ditinggalkan admin harus
/// dilepas (bukan menumpuk sampai tab ditutup). Dibangun ulang saat akun berganti.
final bankSoalAntreanProvider = StreamProvider.autoDispose.family<List<SoalBank>, SaringanBank>((ref, f) {
  return alirAkun(ref, () {
    final repo = ref.watch(repoBimbelProvider);
    final status = f.status;
    final mapel = f.mapel;
    if (status != null && mapel != null) return repo.pantauBankSoalMapelStatus(mapel, status);
    if (status != null) return repo.pantauBankSoalStatus(status);
    if (mapel != null) return repo.pantauBankSoalSemua().map((d) => [for (final s in d) if (s.mapel == mapel) s]);
    return repo.pantauBankSoalSemua();
  });
}, retry: _tanpaUlang);

/// Pemilih gambar pengganti untuk tes (null memakai dialog berkas sistem).
final pemilihGambarBankProvider = Provider<PemilihGambar?>((ref) => null);

/// Nama mapel untuk id: dari mapel program bila ada, lalu mapel bawaan kontrak, selain itu id itu sendiri.
String namaMapelBank(String id, [Iterable<ProgramBimbel> program = const []]) {
  for (final p in program) {
    final m = p.mapelId(id);
    if (m != null && m.nama.isNotEmpty) return m.nama;
  }
  for (final m in Mapel.bawaan) {
    if (m.id == id) return m.nama;
  }
  return id;
}

/// Id mapel yang bisa dipilih admin: mapel bawaan kontrak, lalu mapel semua program.
Set<String> idMapelBank(Iterable<ProgramBimbel> program) => {...Mapel.bawaan.map((m) => m.id), for (final p in program) ...p.mapel.map((m) => m.id)};

/// Tentor yang boleh membuka layar soal: peran tentor dan sudah diterima. [mapel] adalah mapel slotnya yang juga mapel
/// program; [berakhir] true membekukan penulisan (program selesai atau melewati batas akhir).
class AksesTentor {
  const AksesTentor({required this.konteks, required this.mapel, required this.berakhir});

  final KonteksSaya konteks;
  final List<Mapel> mapel;
  final bool berakhir;

  String get uid => konteks.keanggotaan.uid;
  String get programId => konteks.programId;
  String get nama => konteks.keanggotaan.nama;

  /// Boleh membuat dan mengubah soal: punya mapel dan program belum berakhir.
  bool get bisaMenulis => mapel.isNotEmpty && !berakhir;

  /// Nama mapel dari daftar [mapel] atau id itu sendiri.
  String namaMapel(String id) => namaMapelBank(id, [if (konteks.program != null) konteks.program!]);
}

/// Akses tentor akun ini; null bila bukan tentor yang diterima. Jam server (menit) dipakai untuk menentukan program berakhir;
/// bergantung pada detak, jadi layar yang terbuka saat program berakhir ikut membeku penulisannya.
final aksesTentorProvider = Provider<AsyncValue<AksesTentor?>>((ref) {
  final konteks = ref.watch(konteksSayaProvider);
  final sekarang = ref.watch(sekarangMenitProvider);
  return konteks.whenData((k) {
    if (k == null || k.peran != PeranProgram.tentor || !k.diterima) return null;
    final program = k.program;
    // Mapel slot tentor dipotong dengan mapel program; program yang tidak terbaca memakai mapel keanggotaan apa adanya.
    final mapel = [
      for (final id in k.keanggotaan.mapel)
        if (program == null) Mapel(id: id, nama: namaMapelBank(id)) else if (program.mapelId(id) != null) program.mapelId(id)!,
    ];
    return AksesTentor(konteks: k, mapel: mapel, berakhir: program?.sudahBerakhir(sekarang) ?? false);
  });
});
