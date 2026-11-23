import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show penggunaProvider;
import '../../../util/bimbel/layar_nyala.dart';

// Provider milik layar fasilitator (beranda dan layar QR). Semua dapat di-override di tes.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Kunci provider per pertemuan.
typedef KunciPertemuan = ({String programId, String pertemuanId});

/// Semua absen satu pertemuan (stream, maks. 300). Hanya hidup selama layar yang memakainya terbuka.
final absenPertemuanProvider = StreamProvider.autoDispose.family<List<Absen>, KunciPertemuan>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbsenPertemuan(k.programId, k.pertemuanId),
  retry: _tanpaUlang,
);

/// Semua abstrak satu pertemuan (stream, maks. 300), untuk peninjau.
final abstrakPertemuanProvider = StreamProvider.autoDispose.family<List<Abstrak>, KunciPertemuan>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbstrakPertemuan(k.programId, k.pertemuanId),
  retry: _tanpaUlang,
);

/// Skor semua peserta program (dibaca sekali): sumber nama tampil dan kelas. `absen` dan `abstrak` tidak menyimpan nama.
/// Layar memanggil `ref.invalidate` bila ada peserta baru yang belum punya baris skor.
final skorSemuaProvider = FutureProvider.autoDispose.family<List<Skor>, String>(
  (ref, programId) => ref.watch(repoBimbelProvider).ambilPeringkat(programId),
  retry: _tanpaUlang,
);

/// Alamat asal aplikasi (`https://host`) untuk tautan di kode QR. Kosong di luar browser (mis. uji), tempat `Uri.base`
/// bukan alamat http(s); QR lalu menampilkan "belum tersedia" dan kode 6 digit tetap bisa dipakai.
final asalAplikasiProvider = Provider<String>((ref) {
  try {
    return Uri.base.origin;
  } on StateError {
    return '';
  }
});

/// Pengunci layar nyala; diganti dengan palsu di tes.
final layarNyalaProvider = Provider<LayarNyala>((ref) => buatLayarNyala());

/// Akun ini admin. Memuat selama profil belum terbaca.
final adminSayaProvider = Provider<AsyncValue<bool>>((ref) => ref.watch(penggunaProvider).whenData((p) => p?.admin ?? false));

/// Hak membuka layar fasilitator untuk satu slot ([slotId] = `{kelas}_{mapel}`): admin, atau fasilitator diterima yang
/// tercatat di slot itu pada program yang sama. Memuat selama ada sumber yang belum siap.
final aksesFasilitatorProvider = Provider.autoDispose.family<AsyncValue<bool>, ({String programId, String slotId})>((ref, k) {
  final admin = ref.watch(adminSayaProvider);
  if (admin.hasError) return AsyncError<bool>(admin.error!, admin.stackTrace ?? StackTrace.current);
  if (admin.value == true) return const AsyncData(true);
  if (admin.isLoading) return const AsyncLoading<bool>();
  final konteks = ref.watch(konteksSayaProvider);
  return konteks.when(
    loading: () => const AsyncLoading<bool>(),
    error: (e, st) => AsyncError<bool>(e, st),
    data: (c) {
      if (c == null || c.programId != k.programId || c.peran != PeranProgram.fasilitator || !c.diterima) {
        return const AsyncData(false);
      }
      return ref.watch(slotSayaProvider).whenData((slot) => [for (final Slot s in slot) if (s.id == k.slotId && s.fasilitatorUid.contains(c.keanggotaan.uid)) s].isNotEmpty);
    },
  );
});

/// Id slot sebuah pertemuan.
String slotDari(Pertemuan p) => Slot.buatId(p.kelas, p.mapel);
