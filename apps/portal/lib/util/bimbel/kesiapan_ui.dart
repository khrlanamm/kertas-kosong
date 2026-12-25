// Penerjemah hasil `kelolaProgram.kesiapan` (docs/program-bimbel.md bagian 8.3) menjadi model tampilan editor:
// status per langkah, jumlah butir yang perlu perhatian, dan daftar tombol "perbaiki".
// Murni: tidak bergantung pada model Dart lain.

import 'package:material_ui/material_ui.dart' show IconData, Icons;

import '../../data/bimbel/kontrak.dart';

/// Satu butir hasil kesiapan dari server. `langkah` = nama langkah editor.
typedef ButirKesiapan = ({String kode, String pesan, String langkah});

/// Hasil kesiapan dari server.
typedef HasilKesiapan = ({String tahap, List<ButirKesiapan> blokir, List<ButirKesiapan> peringatan});

/// Nama langkah editor, berurutan seperti di editor.
const List<String> langkahEditor = ['info', 'struktur', 'pendaftaran', 'pendaftar', 'penempatan', 'jadwal', 'poin'];

const Map<String, String> _labelLangkah = {
  'info': 'Info',
  'struktur': 'Struktur',
  'pendaftaran': 'Pendaftaran',
  'pendaftar': 'Pendaftar',
  'penempatan': 'Penempatan',
  'jadwal': 'Jadwal',
  'poin': 'Poin',
};

/// Peran pendaftaran, berurutan seperti tab di langkah Pendaftaran.
const List<String> _peranPendaftaran = [Kontrak.peranPeserta, Kontrak.peranTentor, Kontrak.peranFasilitator];

const Map<String, String> _labelPeran = {Kontrak.peranPeserta: 'Peserta', Kontrak.peranTentor: 'Tentor', Kontrak.peranFasilitator: 'Fasilitator'};

/// Label langkah editor ("Penempatan"); nama langkah apa adanya bila tidak dikenal.
String labelLangkah(String langkah) => _labelLangkah[langkah] ?? langkah;

/// Label bagian langkah (peran di Pendaftaran: "Tentor"); nama bagian apa adanya bila tidak dikenal.
String labelBagian(String bagian) => _labelPeran[bagian] ?? bagian;

const Map<String, String> _labelTahap = {
  Kontrak.tahapKesiapanTerbit: 'Siap diterbitkan',
  Kontrak.tahapKesiapanBukaPendaftaran: 'Siap membuka pendaftaran',
  Kontrak.tahapKesiapanMulaiKelas: 'Siap memulai kelas',
};

/// Status satu langkah: `siap` (tidak ada butir), `perhatian` (hanya peringatan), `terblokir` (ada blokir).
enum StatusLangkah { siap, perhatian, terblokir }

/// Ikon bawaan per status.
IconData ikonStatus(StatusLangkah status) => switch (status) {
      StatusLangkah.siap => Icons.check_circle_outline,
      StatusLangkah.perhatian => Icons.warning_amber_rounded,
      StatusLangkah.terblokir => Icons.block,
    };

/// Tampilan satu langkah editor.
class LangkahTampil {
  const LangkahTampil({required this.langkah, required this.label, required this.status, required this.butir});

  final String langkah;
  final String label;
  final StatusLangkah status;

  /// Butir milik langkah ini: blokir dulu, lalu peringatan.
  final List<TombolPerbaiki> butir;

  IconData get ikon => ikonStatus(status);
  int get jumlah => butir.length;
}

/// Satu tombol "perbaiki": membuka [langkah] editor. [blokir] true bila butir ini menghalangi tahap.
class TombolPerbaiki {
  const TombolPerbaiki({required this.kode, required this.pesan, required this.langkah, required this.blokir});

  final String kode;
  final String pesan;
  final String langkah;
  final bool blokir;

  String get label => 'Perbaiki: ${labelLangkah(langkah)}';

  /// Bagian di dalam [langkah] yang perlu dibuka: peran untuk butir langkah Pendaftaran, dibaca dari akhiran kode server
  /// (`waktuDaftarTentor`, `panduanFasilitator`, `kuotaPeserta`) atau kode portal (`jenjang_tentor`, `pendaftaranTutup_tentor`).
  /// Null untuk langkah lain dan kode tanpa peran.
  String? get bagian {
    if (langkah != 'pendaftaran') return null;
    final k = kode.toLowerCase();
    for (final p in _peranPendaftaran) {
      if (k == 'jenjang_$p' || k.endsWith(p)) return p;
    }
    return null;
  }
}

/// Model tampilan kesiapan.
class TampilanKesiapan {
  const TampilanKesiapan({required this.tahap, required this.langkah, required this.tombol});

  final String tahap;

  /// Tepat tujuh langkah menurut [langkahEditor].
  final List<LangkahTampil> langkah;

  /// Semua butir, blokir dulu lalu peringatan, tiap kelompok menurut urutan langkah editor.
  final List<TombolPerbaiki> tombol;

  int get jumlahBlokir => tombol.where((t) => t.blokir).length;
  int get jumlahPeringatan => tombol.length - jumlahBlokir;

  /// Jumlah butir yang perlu perhatian (blokir + peringatan).
  int get jumlahPerluPerhatian => tombol.length;

  bool get adaBlokir => jumlahBlokir > 0;
  bool get siap => tombol.isEmpty;
  String get judulTahap => _labelTahap[tahap] ?? tahap;

  LangkahTampil? untukLangkah(String nama) {
    for (final l in langkah) {
      if (l.langkah == nama) return l;
    }
    return null;
  }
}

/// Langkah yang tidak dikenal (server lebih baru dari klien) dialihkan ke `info` supaya tombol tetap bisa dibuka.
String _langkahAman(String langkah) => langkahEditor.contains(langkah) ? langkah : 'info';

/// Terjemahkan hasil kesiapan. Butir kembar (kode, pesan, dan langkah sama) dihitung sekali.
TampilanKesiapan terjemahkanKesiapan(HasilKesiapan hasil) {
  final terlihat = <String>{};
  final semua = <TombolPerbaiki>[];
  void tambah(List<ButirKesiapan> daftar, bool blokir) {
    for (final b in daftar) {
      final langkah = _langkahAman(b.langkah);
      if (!terlihat.add('$blokir|${b.kode}|$langkah|${b.pesan}')) continue;
      semua.add(TombolPerbaiki(kode: b.kode, pesan: b.pesan, langkah: langkah, blokir: blokir));
    }
  }

  tambah(hasil.blokir, true);
  tambah(hasil.peringatan, false);

  int urutan(TombolPerbaiki t) => langkahEditor.indexOf(t.langkah);
  // Urutan stabil: blokir dulu, lalu menurut langkah; butir sama-langkah tetap menurut urutan server.
  final urut = [
    for (final blokir in [true, false])
      for (final i in List.generate(langkahEditor.length, (i) => i))
        ...semua.where((t) => t.blokir == blokir && urutan(t) == i),
  ];

  final langkah = [
    for (final nama in langkahEditor)
      () {
        final butir = urut.where((t) => t.langkah == nama).toList();
        final status = butir.any((t) => t.blokir)
            ? StatusLangkah.terblokir
            : butir.isNotEmpty
                ? StatusLangkah.perhatian
                : StatusLangkah.siap;
        return LangkahTampil(langkah: nama, label: _labelLangkah[nama]!, status: status, butir: butir);
      }(),
  ];

  return TampilanKesiapan(tahap: hasil.tahap, langkah: langkah, tombol: urut);
}

/// Pesan server bila program terbit disimpan tanpa jenjang untuk [peran] (`peserta`, `tentor`, atau `fasilitator`).
String pesanJenjangKosong(String peran) => 'Centang status yang boleh mendaftar sebagai $peran sebelum program diterbitkan.';

/// [tampilan] ditambah butir penghalang yang diperiksa portal sendiri: `kesiapan` tidak memuat jenjang, padahal server
/// menolak menerbitkan dan menyimpan program tanpanya. [peran] = peran yang belum memilih jenjang. [peringatan] = butir lain
/// yang diperiksa portal sendiri dan tidak menghalangi.
TampilanKesiapan tambahButirJenjang(TampilanKesiapan tampilan, List<String> peran, {List<ButirKesiapan> peringatan = const []}) {
  if (peran.isEmpty && peringatan.isEmpty) return tampilan;
  ButirKesiapan butir(TombolPerbaiki t) => (kode: t.kode, pesan: t.pesan, langkah: t.langkah);
  return terjemahkanKesiapan((
    tahap: tampilan.tahap,
    blokir: [
      for (final p in peran) (kode: 'jenjang_$p', pesan: pesanJenjangKosong(p), langkah: 'pendaftaran'),
      for (final t in tampilan.tombol)
        if (t.blokir) butir(t),
    ],
    peringatan: [
      ...peringatan,
      for (final t in tampilan.tombol)
        if (!t.blokir) butir(t),
    ],
  ));
}

/// Baca hasil callable (peta mentah dari `Callable.call().data`) menjadi [HasilKesiapan]. Bentuk yang salah
/// menghasilkan daftar kosong untuk bagian itu; butir tanpa pesan atau langkah diberi nilai bawaan aman.
HasilKesiapan hasilKesiapanDariPeta(Object? data) {
  final peta = data is Map ? data : const {};
  List<ButirKesiapan> baca(Object? v) {
    if (v is! List) return const [];
    return [
      for (final e in v)
        if (e is Map)
          (
            kode: '${e['kode'] ?? ''}',
            pesan: '${e['pesan'] ?? ''}',
            langkah: '${e['langkah'] ?? 'info'}',
          ),
    ];
  }

  return (tahap: '${peta['tahap'] ?? Kontrak.tahapKesiapanTerbit}', blokir: baca(peta['blokir']), peringatan: baca(peta['peringatan']));
}
