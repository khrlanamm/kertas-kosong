import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/tulis_materi.dart';
import '../fasilitator/penyedia_fasilitator.dart' show KunciSlot, aksesSlot;

// Provider milik layar tentor. Semuanya dapat di-override di tes: `materiTentorProvider` dan `hadirTentorProvider` ikut
// `repoBimbelProvider`; pemilih berkas dan pembuka tautan berdiri sendiri supaya tes tidak membuka dialog atau tab sungguhan.

/// Pasangan program dan pertemuan sebagai kunci family.
typedef KunciPertemuan = ({String programId, String pertemuanId});

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Hak mengelola materi satu slot: admin, atau tentor diterima yang tercatat di slot itu.
final aksesMateriProvider = Provider.autoDispose.family<AsyncValue<bool>, KunciSlot>(
  (ref, k) => aksesSlot(ref, k, PeranProgram.tentor, (slot, uid) => slot.tentornya(uid)),
);

/// Materi satu pertemuan, diurutkan menurut waktu dibuat (yang belum punya waktu server paling akhir), lalu nomor.
final materiTentorProvider = StreamProvider.autoDispose.family<List<Materi>, KunciPertemuan>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauMateri(k.programId, k.pertemuanId).map(urutkanMateri),
  retry: _tanpaUlang,
);

/// Urut menurut `dibuat` (null terakhir), lalu nomor id.
List<Materi> urutkanMateri(List<Materi> daftar) {
  final salinan = [...daftar];
  salinan.sort((a, b) {
    final da = a.dibuat;
    final db = b.dibuat;
    if (da != null && db != null) {
      final c = da.compareTo(db);
      if (c != 0) return c;
    } else if (da != null) {
      return -1;
    } else if (db != null) {
      return 1;
    }
    return (a.nomor ?? 0).compareTo(b.nomor ?? 0);
  });
  return salinan;
}

/// Absen satu pertemuan (hanya dipakai bila pertemuan sudah mulai).
final hadirTentorProvider = StreamProvider.autoDispose.family<List<Absen>, KunciPertemuan>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbsenPertemuan(k.programId, k.pertemuanId),
  retry: _tanpaUlang,
);

/// Ringkasan soal bank milik tentor: jumlah per status.
final soalSayaTentorProvider = StreamProvider.autoDispose.family<Map<StatusBank, int>, String>(
  (ref, uid) => ref.watch(repoBimbelProvider).pantauBankSoalSaya(uid).map((daftar) {
    final hasil = {for (final s in StatusBank.values) s: 0};
    for (final soal in daftar) {
      hasil[soal.status] = (hasil[soal.status] ?? 0) + 1;
    }
    return hasil;
  }),
  retry: _tanpaUlang,
);

/// Pemilih berkas materi. Mengembalikan null bila pengguna membatalkan.
typedef PemilihBerkas = Future<BerkasPilihan?> Function();

/// Pemilih berkas asli (file_picker). Ukuran diperiksa sebelum isinya dibaca, jadi berkas besar tidak memenuhi memori.
Future<BerkasPilihan?> pilihBerkasMateri() async {
  final hasil = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: tipePerEkstensiMateri.keys.toList());
  if (hasil.isEmpty) return null;
  final f = hasil.first;
  final ukuran = await f.length() ?? 0;
  if (ukuran > Kontrak.batasMateriUkuranMaksByte) return BerkasPilihan(nama: f.name, ukuran: ukuran);
  final data = await f.readAsBytes();
  return BerkasPilihan(nama: f.name, ukuran: data.length, data: data);
}

final pemilihBerkasProvider = Provider<PemilihBerkas>((ref) => pilihBerkasMateri);

/// Pembuka tautan dan unduhan: tab baru. Diganti di tes.
final pembukaTautanProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank'),
);
