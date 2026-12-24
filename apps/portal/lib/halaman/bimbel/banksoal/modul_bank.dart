import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../data/providers.dart' show semuaUjianProvider;
import 'penyedia_bank.dart';

// Bank soal admin sebagai modul bernomor (A-188): satu modul per mapel, nomor per modul menurut waktu dibuat. Semua hitungan,
// nomor, filter, dan urutan pindah soal dihitung di klien dari satu kueri [bankSoalSemuaProvider], jadi halaman daftar dan
// halaman soal selalu sepakat.

/// Keadaan soal seperti dilihat admin. Sama dengan [StatusBank], kecuali draf tentor yang belum diajukan dipisah: admin belum
/// boleh menyetujuinya.
enum JenisSoal {
  diajukan(Kontrak.statusBankDiajukan, 'Diajukan'),
  draf(Kontrak.statusBankDraf, 'Draf'),
  perluRevisi(Kontrak.statusBankPerluRevisi, 'Perlu revisi'),
  disetujui(Kontrak.statusBankDisetujui, 'Disetujui'),
  drafTentor('draf_tentor', 'Draf tentor');

  const JenisSoal(this.kunci, this.label);

  /// Nilai di alamat halaman (query `status`).
  final String kunci;
  final String label;

  static JenisSoal? dariKunci(String? v) => values.where((j) => j.kunci == v).firstOrNull;

  static JenisSoal dari(SoalBank b) => switch (b.status) {
    StatusBank.diajukan => diajukan,
    StatusBank.perluRevisi => perluRevisi,
    StatusBank.disetujui => disetujui,
    StatusBank.draf => b.drafAdmin ? draf : drafTentor,
  };

  /// Masih menunggu keputusan admin: bisa langsung disetujui.
  bool get bisaDisetujui => this == diajukan || this == draf;
}

/// Satu soal beserta nomornya di modul mapelnya.
class SoalBernomor {
  const SoalBernomor({required this.nomor, required this.butir, required this.dipakai});

  final int nomor;
  final SoalBank butir;

  /// Tryout yang memakai soal ini, tanpa tryout yang sudah dihapus.
  final List<PemakaianBank> dipakai;

  String get id => butir.id;
  JenisSoal get jenis => JenisSoal.dari(butir);
  bool get sudahDipakai => dipakai.isNotEmpty;

  /// Apakah soal ini ada di tryout [ujianId]. [isi] adalah isi tryout itu menurut `bankDiTryoutProvider`; selagi null, catatan
  /// pemakaian yang dipakai.
  bool adaDi(String ujianId, Set<String>? isi) => isi?.contains(id) ?? dipakai.any((p) => p.ujianId == ujianId);

  /// Kata untuk kotak nomor, mis. "Draf, belum dipakai".
  String get keterangan => '${jenis.label}, ${sudahDipakai ? 'sudah dipakai' : 'belum dipakai'}';
}

/// Semua soal satu mapel, urut nomor.
class ModulBank {
  const ModulBank({required this.mapel, required this.soal});

  final String mapel;
  final List<SoalBernomor> soal;

  int jumlah(JenisSoal j) => soal.where((s) => s.jenis == j).length;
  int get terpakai => soal.where((s) => s.sudahDipakai).length;
}

/// Filter nomor: [status] null = semua status, [dipakai] null = semua, true = sudah dipakai, false = belum.
class FilterBank {
  const FilterBank({this.status, this.dipakai});

  /// Dari query alamat (`status`, `pakai`); nilai yang tidak dikenal diabaikan.
  FilterBank.dariQuery(Map<String, String> q)
    : status = JenisSoal.dariKunci(q['status']),
      dipakai = switch (q['pakai']) {
        'sudah' => true,
        'belum' => false,
        _ => null,
      };

  final JenisSoal? status;
  final bool? dipakai;

  bool get kosong => status == null && dipakai == null;
  String? get kunciPakai => switch (dipakai) {
    true => 'sudah',
    false => 'belum',
    null => null,
  };

  /// Mis. "Draf, belum dipakai"; kosong bila tanpa filter.
  String get keterangan => [?status?.label, if (dipakai != null) dipakai! ? 'sudah dipakai' : 'belum dipakai'].join(', ');

  bool cocok(SoalBernomor s) => (status == null || s.jenis == status) && (dipakai == null || s.sudahDipakai == dipakai);

  @override
  bool operator ==(Object other) => other is FilterBank && other.status == status && other.dipakai == dipakai;

  @override
  int get hashCode => Object.hash(status, dipakai);
}

/// Seluruh bank soal yang sudah disusun per modul.
class SusunanBank {
  SusunanBank(this.modul, {this.terpotong = false}) : semua = [for (final m in modul) ...m.soal];

  final List<ModulBank> modul;

  /// Semua soal menurut urutan modul lalu nomor; dasar Sebelumnya dan Berikutnya.
  final List<SoalBernomor> semua;

  /// Kueri mencapai batasnya: masih ada soal lama yang tidak termuat, jadi nomor dan jumlah belum tentu lengkap.
  final bool terpotong;

  int get terpakai => semua.where((s) => s.sudahDipakai).length;
  int jumlah(JenisSoal j) => semua.where((s) => s.jenis == j).length;

  SoalBernomor? cari(String id) => semua.where((s) => s.id == id).firstOrNull;
  ModulBank? modulMapel(String mapel) => modul.where((m) => m.mapel == mapel).firstOrNull;

  /// Soal terdekat sesudah ([arah] 1) atau sebelum ([arah] -1) soal [id] yang cocok dengan [filter], melewati batas modul.
  /// Dihitung dari letak soal, bukan dari daftar hasil filter: soal yang baru disetujui keluar dari filter Draf, tetapi
  /// letaknya tetap.
  SoalBernomor? tetangga(String id, FilterBank filter, int arah) {
    final i = semua.indexWhere((s) => s.id == id);
    if (i < 0) return null;
    final jalan = arah > 0 ? semua.skip(i + 1) : semua.take(i).toList().reversed;
    return jalan.where(filter.cocok).firstOrNull;
  }

  /// Soal berikutnya yang masih menunggu keputusan admin dan cocok dengan [filter]; sesudah soal terakhir kembali ke awal.
  SoalBernomor? berikutnyaDitinjau(String id, FilterBank filter) {
    final i = semua.indexWhere((s) => s.id == id);
    bool perlu(SoalBernomor s) => s.id != id && s.jenis.bisaDisetujui && filter.cocok(s);
    return semua.skip(i + 1).where(perlu).firstOrNull ?? semua.take(i < 0 ? 0 : i).where(perlu).firstOrNull;
  }
}

/// Susun [soal] menjadi modul. Modul mengikuti [urutanMapel] (juga yang belum punya soal), lalu mapel lain yang hanya ada di
/// soal. Nomor menurut waktu dibuat, lalu id; dihitung atas semua soal termasuk draf, jadi filter tidak menggeser nomor.
/// [ujianAda] null berarti daftar tryout belum diketahui: semua catatan pemakaian dianggap berlaku.
SusunanBank susunBank(List<SoalBank> soal, {Iterable<String> urutanMapel = const [], Set<String>? ujianAda}) {
  final perMapel = <String, List<SoalBank>>{for (final m in urutanMapel) m: []};
  for (final s in soal) {
    (perMapel[s.mapel] ??= []).add(s);
  }
  int banding(SoalBank a, SoalBank b) {
    final wa = a.dibuat, wb = b.dibuat;
    // Soal yang baru disimpan belum membawa waktu server: taruh paling akhir.
    if (wa == null || wb == null) return wa == wb ? a.id.compareTo(b.id) : (wa == null ? 1 : -1);
    final w = wa.compareTo(wb);
    return w != 0 ? w : a.id.compareTo(b.id);
  }

  return SusunanBank([
    for (final MapEntry(key: mapel, value: daftar) in perMapel.entries)
      ModulBank(
        mapel: mapel,
        soal: [
          for (final (i, s) in (daftar..sort(banding)).indexed)
            SoalBernomor(
              nomor: i + 1,
              butir: s,
              dipakai: [
                for (final p in s.dipakaiDi)
                  if (ujianAda == null || ujianAda.contains(p.ujianId)) p,
              ],
            ),
        ],
      ),
  ], terpotong: soal.length >= Kontrak.batasLimitBankSoal);
}

/// Bank soal tersusun untuk semua layar admin.
final susunanBankProvider = Provider.autoDispose<AsyncValue<SusunanBank>>((ref) {
  final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
  final ujian = ref.watch(semuaUjianProvider).value;
  return ref
      .watch(bankSoalSemuaProvider)
      .whenData((soal) => susunBank(soal, urutanMapel: idMapelBank(program), ujianAda: ujian == null ? null : {for (final u in ujian) u.id}));
});

final RegExp _idImpor = RegExp(r'^to(\d)-[a-z]+-(\d+)$');

/// Asal soal impor tryout tahun lalu, dibaca dari idnya (`to1-pu-05`, lihat functions/scripts/impor-bank-soal.mjs); null untuk
/// soal yang ditulis di portal, yang idnya acak.
String? asalSoal(String id) {
  final m = _idImpor.firstMatch(id);
  return m == null ? null : 'Tryout ${m[1]} tahun lalu, nomor ${int.parse(m[2]!)}';
}
