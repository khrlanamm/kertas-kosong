import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../layanan/bimbel/repo_bimbel.dart';
import '../../util/bimbel/kabar.dart';
import '../model.dart' show Pendaftar;
import '../providers.dart' show AkunIni, repoProvider;
import 'model_kabar.dart';
import 'providers_bimbel.dart';

// Provider kabar untuk anggota (lonceng, popup, halaman Kabar) dan admin (langkah Kabar, halaman kabar umum). Seperti
// provider bimbel lain: tanpa ulang otomatis saat galat, dan pendengar hanya dibuka selama ada akun.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Pendaftaran milik sendiri di semua program, dari kueri collection group `pendaftar` yang sama dengan
/// `pendaftaranSayaProvider`. Terpisah supaya galatnya tidak diulang terus di belakang layar: lonceng dan popup cukup diam.
final pendaftaranKabarSayaProvider = StreamProvider<List<Pendaftar>>(
  (ref) => alirAkun(ref, () => ref.watch(repoProvider).pantauPendaftaranSaya(ref.watch(uidAktifProvider)!)),
  retry: _tanpaUlang,
);

/// Program tempat akun ini diterima (paling banyak 10 terbaru), dengan peran dan kelasnya.
final anggotaKabarSayaProvider = Provider<AsyncValue<List<AnggotaKabar>>>(
  (ref) => ref.watch(pendaftaranKabarSayaProvider).akunIni.whenData((daftar) => anggotaKabarDari(daftar)),
);

/// Kabar terbit satu program (anggota diterima).
final kabarProgramSayaProvider = StreamProvider.autoDispose.family<List<Kabar>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauKabarProgram(pid)),
  retry: _tanpaUlang,
);

/// Kabar umum yang terbit.
final kabarUmumProvider = StreamProvider.autoDispose<List<Kabar>>(
  (ref) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauKabarUmum()),
  retry: _tanpaUlang,
);

/// Jawaban formulir milik sendiri di satu program.
final jawabanKabarSayaProvider = StreamProvider.autoDispose.family<List<JawabanKabar>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauJawabanSaya(pid, ref.watch(uidAktifProvider)!)),
  retry: _tanpaUlang,
);

/// `bacaanKabar/{uid}` milik sendiri; null bila belum ada.
final bacaanKabarProvider = StreamProvider.autoDispose<BacaanKabar?>(
  (ref) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauBacaanKabar(ref.watch(uidAktifProvider)!)),
  retry: _tanpaUlang,
);

/// Jam server untuk jendela waktu kabar dan hitungan kabar baru, dibulatkan ke akhir menitnya supaya hanya berganti sekali semenit. Bukan
/// ke awal menit: kabar yang mulai saat diterbitkan baru akan tampil pada menit berikutnya. Waktu yang dipilih admin selalu tepat di awal
/// menit, jadi tidak ada yang tampil atau ditutup lebih cepat.
final menitKabarProvider = Provider.autoDispose<DateTime>((ref) {
  final jam = ref.read(jamServerProvider);
  final menit = ref.watch(detakDetikProvider.select((a) => (a.value ?? jam.sekarang()).millisecondsSinceEpoch ~/ 60000));
  return DateTime.fromMillisecondsSinceEpoch(menit * 60000 + 59999);
});

/// Semua kabar yang terlihat akun ini dan status bacanya. Memuat selama salah satu sumber belum datang. Galat pendaftaran,
/// kabar umum, atau bacaan menjadi galat; galat kabar atau jawaban SATU program (mis. baru saja dikeluarkan) dilewati
/// supaya kabar program lain tetap tampil. Daftar program hanya dibaca bila ada pesan penerimaan: pesan program yang sudah selesai
/// berhenti muncul (A-199); bila daftarnya gagal dimuat, tidak ada yang dianggap selesai.
final keadaanKabarProvider = Provider.autoDispose<AsyncValue<KeadaanKabar>>((ref) {
  final anggota = ref.watch(anggotaKabarSayaProvider);
  final umum = ref.watch(kabarUmumProvider);
  final bacaan = ref.watch(bacaanKabarProvider);
  for (final a in <AsyncValue<Object?>>[anggota, umum, bacaan]) {
    if (a case AsyncError(:final error, :final stackTrace)) return AsyncError<KeadaanKabar>(error, stackTrace);
  }
  if (!anggota.hasValue || !umum.hasValue || !bacaan.hasValue) return const AsyncLoading<KeadaanKabar>();
  final daftar = anggota.requireValue;
  final kabarProgram = <String, List<Kabar>>{};
  final jawaban = <String, List<JawabanKabar>>{};
  var memuat = false;
  for (final a in daftar) {
    final k = ref.watch(kabarProgramSayaProvider(a.programId));
    final j = ref.watch(jawabanKabarSayaProvider(a.programId));
    if (k.isLoading && !k.hasValue || j.isLoading && !j.hasValue) {
      memuat = true;
      continue;
    }
    kabarProgram[a.programId] = k.value ?? const <Kabar>[];
    jawaban[a.programId] = j.value ?? const <JawabanKabar>[];
  }
  if (memuat) return const AsyncLoading<KeadaanKabar>();
  final sekarang = ref.watch(menitKabarProvider);
  var selesai = const <String>{};
  if (kabarProgram.values.any((k) => k.any((x) => x.penerimaan))) {
    // Satu teks supaya perubahan lain di daftar program tidak menyusun ulang kabar. Id program tidak memuat spasi.
    final id = ref.watch(
      programTerbitBimbelProvider.select((a) {
        final program = a.value;
        if (program == null) return a.hasError ? '' : null;
        return [for (final p in program) if (p.sudahBerakhir(sekarang)) p.id].join(' ');
      }),
    );
    if (id == null) return const AsyncLoading<KeadaanKabar>();
    selesai = id.split(' ').toSet();
  }
  return AsyncData(
    susunKeadaanKabar(
      anggota: daftar,
      kabarUmum: umum.requireValue,
      kabarProgram: kabarProgram,
      jawaban: jawaban,
      bacaan: bacaan.requireValue,
      sekarang: sekarang,
      selesai: selesai,
    ),
  );
});

/// Popup yang sudah ditutup atau ditahan selama sesi ini, mis. dengan tombol **Nanti** atau **Lewati semua**
/// ([Kabar.kunciTerbit]). Tidak autoDispose: bertahan selama tab terbuka, dan kosong lagi saat akun berganti.
final kabarDitundaProvider = NotifierProvider<KabarDitunda, Set<String>>(KabarDitunda.new);

class KabarDitunda extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.watch(uidAktifProvider);
    return const <String>{};
  }

  void tunda(String kunci) => tundaSemua([kunci]);

  void tundaSemua(Iterable<String> kunci) => state = {...state, ...kunci};
}

/// Tandai semua kabar sudah dilihat (waktu server). [bacaan] = dokumen bacaan yang sudah termuat (null bila belum ada).
Future<void> tandaiKabarDilihat(RepoBimbel repo, String uid, BacaanKabar? bacaan) =>
    repo.tulisBacaanKabar(uid, dikonfirmasi: bacaan?.dikonfirmasi ?? const <String>[]);

/// Simpan konfirmasi popup info [k] tanpa mengubah `terakhirDilihat`. Konfirmasi terbitan sebelumnya diganti, jadi satu kabar
/// memakai satu butir. Tanpa dokumen bacaan, `terakhirDilihat` diisi awal epoch supaya kabar lain tetap terhitung baru.
Future<void> konfirmasiKabar(RepoBimbel repo, String uid, BacaanKabar? bacaan, Kabar k) => repo.tulisBacaanKabar(
  uid,
  terakhirDilihat: bacaan == null ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true) : bacaan.terakhirDilihat,
  dikonfirmasi: [
    for (final b in bacaan?.dikonfirmasi ?? const <String>[])
      if (!b.startsWith('${k.kunciBacaan}@')) b,
    k.kunciTerbit,
  ],
);

// ---------------------------------------------------------------------------------------------
// Admin

/// Semua kabar program termasuk draf (admin).
final kabarProgramAdminProvider = StreamProvider.autoDispose.family<List<Kabar>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauKabarProgramAdmin(pid)),
  retry: _tanpaUlang,
);

/// Semua kabar umum termasuk draf (admin).
final kabarAdminProvider = StreamProvider.autoDispose<List<Kabar>>(
  (ref) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauKabarAdmin()),
  retry: _tanpaUlang,
);
