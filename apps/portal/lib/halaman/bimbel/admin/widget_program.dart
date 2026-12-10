import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/jadwal_grid.dart' show awalHariWib, geserTanggal;
import '../../../util/waktu.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/konten.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';

// Bagian bersama editor program admin: kontrak antara kerangka editor dan tiap langkah, dan widget kecil yang dipakai
// beberapa langkah (tombol tanggal, penyimpan, editor Markdown, dialog salin).

/// Pesan server untuk token konkurensi yang basi (kontrak bagian 8.3).
const String pesanKonflikSimpan = 'Data sudah diubah orang lain. Muat ulang.';

/// Apakah [galat] adalah galat konflik token `simpan`.
bool galatKonflik(Object galat) => GalatBimbel.dari(galat).pesan == pesanKonflikSimpan;

/// Mengirim satu langkah ke `kelolaProgram.simpan`. Mengembalikan null bila berhasil, selain itu pesan galat Indonesia.
/// [diam] true: galat tidak ditampilkan sebagai pesan (pemanggil menampilkannya sendiri, mis. dalam dialog).
typedef SimpanLangkah = Future<String?> Function(Map<String, Object?> perubahan, {String? konfirmasi, bool diam});

/// Permintaan membuka satu bagian di dalam langkah (mis. tab peran `tentor` di Pendaftaran), dari tautan panel kesiapan atau
/// query `bagian`. [nomor] naik di setiap permintaan, jadi permintaan bagian yang sama untuk kedua kalinya (sesudah admin
/// pindah tab sendiri) tetap dikenali sebagai permintaan baru.
@immutable
class PermintaanBagian {
  const PermintaanBagian(this.bagian, this.nomor);

  final String bagian;
  final int nomor;
}

/// Yang diberikan kerangka editor ke setiap langkah.
class KonteksLangkah {
  const KonteksLangkah({
    required this.program,
    required this.bacaSaja,
    required this.simpan,
    required this.padaBerubah,
    required this.padaTulisSendiri,
    this.bagian,
  });

  final ProgramBimbel program;

  /// Program selesai atau sedang dihapus: semua isian nonaktif.
  final bool bacaSaja;
  final SimpanLangkah simpan;

  /// Dipanggil langkah saat ada atau tidaknya perubahan yang belum disimpan berganti.
  final ValueChanged<bool> padaBerubah;

  /// Untuk aksi di luar [simpan] yang membuat server memperbarui dokumen program: `true` sebelum memanggil (versi
  /// berikutnya milik admin ini sendiri), `false` bila aksinya gagal.
  final ValueChanged<bool> padaTulisSendiri;

  /// Bagian langkah yang diminta dibuka (lihat [PermintaanBagian]); null bila tidak ada.
  final PermintaanBagian? bagian;
}

/// Saluran laporan "ada perubahan yang belum disimpan" untuk langkah yang tidak memakai [KonteksLangkah] (Jadwal, Penempatan,
/// editor Hadiah dan Kabar). Editor program memasangnya di atas isi langkah; di luar editor (mis. halaman `/admin/kabar` atau
/// tes langkah mandiri) saluran ini tidak ada dan laporan diabaikan. Langkah melapor lewat [LaporBerubah].
class SaluranBerubah extends InheritedWidget {
  const SaluranBerubah({super.key, required this.padaBerubah, required super.child});

  final ValueChanged<bool> padaBerubah;

  /// Tanpa mendaftar sebagai pendengar: laporan tidak perlu membangun ulang langkah saat saluran berganti.
  static SaluranBerubah? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<SaluranBerubah>();

  @override
  bool updateShouldNotify(SaluranBerubah lama) => false;
}

/// Pelapor perubahan untuk State langkah: panggil [laporBerubah] setiap build (atau setiap keadaan berganti). Laporan dikirim
/// sesudah frame (aman dipanggil dari build), nilai yang sama tidak dikirim ulang, dan langkah yang dibuang saat masih
/// melaporkan perubahan melaporkan `false` sesudah frame.
mixin LaporBerubah<T extends StatefulWidget> on State<T> {
  SaluranBerubah? _saluran;
  bool _terkirim = false;
  bool _terbaru = false;
  bool _menunggu = false;

  void laporBerubah(bool berubah) {
    _terbaru = berubah;
    if (mounted) _saluran = SaluranBerubah.maybeOf(context);
    if (_menunggu || _saluran == null || _terbaru == _terkirim) return;
    _menunggu = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _menunggu = false;
        final saluran = _saluran;
        if (saluran == null || !mounted || _terbaru == _terkirim) return;
        _terkirim = _terbaru;
        saluran.padaBerubah(_terkirim);
      })
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    final saluran = _saluran;
    if (saluran != null && _terkirim) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => saluran.padaBerubah(false))
        ..ensureVisualUpdate();
    }
    super.dispose();
  }
}

/// Program tidak boleh diubah lagi.
bool programBacaSaja(ProgramBimbel p) => p.status == StatusProgram.selesai || p.status == StatusProgram.dihapus;

/// Jalankan [aksi]; galatnya ditampilkan sebagai pesan Indonesia dan hasilnya null.
Future<T?> cobaAksi<T>(BuildContext context, Future<T> Function() aksi) async {
  try {
    return await aksi();
  } catch (e) {
    if (context.mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    return null;
  }
}

// ---------------------------------------------------------------------------------------------
// Tanggal

/// `YYYY-MM-DD` dari komponen tanggal [t].
String teksTanggalWib(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// Hari ini menurut WIB sebagai `YYYY-MM-DD`.
String hariIniWib() => teksTanggalWib(keWib(DateTime.now()));

/// Tanggal panjang Indonesia dari teks `YYYY-MM-DD`; teks apa adanya bila tidak sah.
String tanggalIndonesia(String teks) => Fase.tanggal(teks) == null ? teks : formatTanggal(awalHariWib(teks));

/// Tanggal paling awal untuk `berakhir`: tanggal selesai fase terakhir ditambah max(7, abstrakHari) hari (kontrak bagian 3).
/// Null bila belum ada fase dengan tanggal sah.
String? tanggalBatasBerakhir(List<Fase> fase, int abstrakHari) {
  if (fase.isEmpty || Fase.tanggal(fase.last.selesai) == null) return null;
  final hari = abstrakHari > Kontrak.batasBerakhirMinHari ? abstrakHari : Kontrak.batasBerakhirMinHari;
  return geserTanggal(fase.last.selesai, hari);
}

/// Batas `berakhir` terkecil sebagai waktu: akhir fase terakhir (23.59 WIB) ditambah max(7, abstrakHari) hari, atau null.
DateTime? batasBerakhirMinimal(List<Fase> fase, int abstrakHari) {
  if (fase.isEmpty) return null;
  final akhir = fase.last.akhir;
  if (akhir == null) return null;
  final hari = abstrakHari > Kontrak.batasBerakhirMinHari ? abstrakHari : Kontrak.batasBerakhirMinHari;
  return akhir.add(Duration(days: hari));
}

/// Pilih tanggal kalender (WIB). Mengembalikan `YYYY-MM-DD` atau null bila dibatalkan. [minimal] dan [maksimal] (`YYYY-MM-DD`)
/// membatasi tanggal yang bisa dipilih; teks kosong atau tidak sah berarti tanpa batas.
Future<String?> pilihTanggalWib(BuildContext context, {String? awal, String? minimal, String? maksimal, String bantuan = 'Pilih tanggal (WIB)'}) async {
  DateTime? hari(String? teks) {
    final t = teks == null ? null : Fase.tanggal(teks);
    return t == null ? null : DateTime(t.year, t.month, t.day);
  }

  final tersimpan = hari(awal);
  final wib = keWib(DateTime.now());
  final bawah = hari(minimal);
  var batasBawah = bawah ?? DateTime(2024);
  var batasAtas = hari(maksimal) ?? DateTime(2035, 12, 31);
  // Batas di luar rentang bawaan tidak boleh membalik rentang pemilih (showDatePicker menuntut awal <= akhir).
  if (batasAtas.isBefore(batasBawah)) {
    if (bawah != null) {
      batasAtas = batasBawah;
    } else {
      batasBawah = batasAtas;
    }
  }
  var mulai = tersimpan ?? DateTime(wib.year, wib.month, wib.day);
  if (mulai.isBefore(batasBawah)) mulai = batasBawah;
  if (mulai.isAfter(batasAtas)) mulai = batasAtas;
  final hasil = await showDatePicker(context: context, initialDate: mulai, firstDate: batasBawah, lastDate: batasAtas, helpText: bantuan);
  return hasil == null ? null : teksTanggalWib(hasil);
}

/// Pilih tanggal lalu jam (WIB). Null bila dibatalkan.
Future<DateTime?> pilihWaktuWib(BuildContext context, DateTime? awal) async {
  final wib = keWib(awal ?? DateTime.now());
  final tanggal = await showDatePicker(
    context: context,
    initialDate: DateTime(wib.year, wib.month, wib.day).isBefore(DateTime(2024)) ? DateTime(2024) : DateTime(wib.year, wib.month, wib.day),
    firstDate: DateTime(2024),
    lastDate: DateTime(2035, 12, 31),
    helpText: 'Pilih tanggal (WIB)',
  );
  if (tanggal == null || !context.mounted) return null;
  final jam = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: wib.hour, minute: wib.minute),
    helpText: 'Pilih jam (WIB)',
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
  );
  return jam == null ? null : dariWib(tanggal, jam);
}

/// Tombol yang menampilkan satu tanggal (`YYYY-MM-DD`) dan membuka pemilih tanggal.
class TombolTanggal extends StatelessWidget {
  const TombolTanggal({super.key, required this.label, required this.nilai, required this.padaPilih, this.aktif = true});

  final String label;

  /// Teks `YYYY-MM-DD`, atau null bila belum dipilih.
  final String? nilai;
  final VoidCallback padaPilih;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    final teks = nilai == null || nilai!.isEmpty ? 'belum dipilih' : tanggalIndonesia(nilai!);
    return Semantics(
      button: true,
      label: '$label, $teks',
      excludeSemantics: true,
      enabled: aktif,
      // excludeSemantics membuang aksi tap milik tombol, jadi aksinya dipasang lagi lewat onTap.
      onTap: aktif ? padaPilih : null,
      child: OutlinedButton.icon(onPressed: aktif ? padaPilih : null, icon: const Icon(Icons.event), label: Text('$label: $teks')),
    );
  }
}

/// Tombol yang menampilkan satu waktu (tanggal dan jam WIB) dengan tombol hapus bila terisi.
class TombolWaktu extends StatelessWidget {
  const TombolWaktu({super.key, required this.label, required this.nilai, required this.padaPilih, this.padaHapus, this.aktif = true});

  final String label;
  final DateTime? nilai;
  final VoidCallback padaPilih;
  final VoidCallback? padaHapus;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    final teks = nilai == null ? 'belum diatur' : formatTanggalSingkat(nilai!);
    return Wrap(
      spacing: Jarak.s1,
      runSpacing: Jarak.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          button: true,
          label: '$label, $teks',
          excludeSemantics: true,
          enabled: aktif,
          onTap: aktif ? padaPilih : null,
          child: OutlinedButton.icon(onPressed: aktif ? padaPilih : null, icon: const Icon(Icons.event), label: Text('$label: $teks')),
        ),
        if (nilai != null && padaHapus != null && aktif) IconButton(tooltip: 'Kosongkan $label', onPressed: padaHapus, icon: const Icon(Icons.close)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Tampilan umum

/// Label status program. Teks selalu ada, jadi artinya tidak bergantung pada warna. Draf netral (abu), terbit hijau, selesai
/// tinta, dan sedang dihapus merah.
class LabelStatusProgram extends StatelessWidget {
  const LabelStatusProgram(this.status, {super.key});

  final StatusProgram status;

  @override
  Widget build(BuildContext context) => switch (status) {
    StatusProgram.draf => const Label('Draf', warna: Warna.teksRedup),
    StatusProgram.terbit => const Label('Terbit', nada: Nada.sukses),
    StatusProgram.selesai => const Label('Selesai', nada: Nada.info),
    StatusProgram.dihapus => const Label('Sedang dihapus', nada: Nada.bahaya),
  };
}

/// Keterangan langkah yang sedang dibuka di editor program, diberikan kerangka editor ke isi langkah. [KepalaLangkah] di
/// dalam isi langkah membacanya; langkah yang dipasang sendiri (tanpa editor) tidak punya kepala bawaan.
class InfoLangkah extends InheritedWidget {
  const InfoLangkah({super.key, required this.judul, required this.keterangan, required this.kelompok, required super.child});

  final String judul;
  final String keterangan;

  /// Kelompok langkah di navigasi editor, mis. "Siapkan" atau "Jalankan".
  final String kelompok;

  static InfoLangkah? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InfoLangkah>();

  @override
  bool updateShouldNotify(InfoLangkah lama) => judul != lama.judul || keterangan != lama.keterangan || kelompok != lama.kelompok;
}

/// Kepala satu langkah editor: kelompok langkah (eyebrow), judul halaman, dan keterangan, satu gaya dengan [KepalaHalaman].
/// Tanpa [judul], judul dan keterangan diambil dari [InfoLangkah] editor; di luar editor kepala ini kosong. Langkah yang
/// punya judul sendiri (mis. "Pendaftar") memberi [judul] dan [keterangan], dan kepalanya selalu tampil.
class KepalaLangkah extends StatelessWidget {
  const KepalaLangkah({super.key, this.judul, this.keterangan});

  final String? judul;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    final info = InfoLangkah.maybeOf(context);
    final teksJudul = judul ?? info?.judul;
    if (teksJudul == null) return const SizedBox.shrink();
    return KepalaHalaman(
      ringkas: true,
      eyebrow: info?.kelompok.toUpperCase(),
      judul: teksJudul,
      keterangan: judul == null ? info?.keterangan : keterangan,
      jarakBawah: Jarak.s4,
    );
  }
}

/// Daftar galat validasi lokal dengan ikon dan judul.
class DaftarGalat extends StatelessWidget {
  const DaftarGalat(this.galat, {super.key, this.judul = 'Perlu diperbaiki'});

  final List<String> galat;
  final String judul;

  @override
  Widget build(BuildContext context) {
    if (galat.isEmpty) return const SizedBox.shrink();
    return Spanduk(
      nada: Nada.bahaya,
      judul: judul,
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final g in galat) Padding(padding: const EdgeInsets.only(top: 2), child: Text('• $g')),
        ],
      ),
    );
  }
}

/// Tombol Simpan sebuah langkah dengan penanda "Belum disimpan". Dinonaktifkan selama proses dan bila tidak ada perubahan.
class BarisSimpan extends StatelessWidget {
  const BarisSimpan({super.key, required this.berubah, required this.sibuk, required this.padaSimpan, this.bacaSaja = false});

  final bool berubah;
  final bool sibuk;
  final VoidCallback padaSimpan;
  final bool bacaSaja;

  @override
  Widget build(BuildContext context) {
    if (bacaSaja) return const SizedBox.shrink();
    return Wrap(
      spacing: Jarak.s4,
      runSpacing: Jarak.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton(
          onPressed: !berubah || sibuk ? null : padaSimpan,
          child: sibuk
              ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Flexible(child: Text('Menyimpan'))],
                )
              : const Text('Simpan'),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(berubah ? Icons.edit_note : Icons.check_circle_outline, size: 20, color: berubah ? Warna.raguTeks : Warna.benar),
            const SizedBox(width: 6),
            Flexible(
              child: Text(berubah ? 'Belum disimpan' : 'Tersimpan', style: TextStyle(color: berubah ? Warna.raguTeks : Warna.benar, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Kolom angka bulat (digit saja) dengan label dan keterangan galat.
class KolomAngka extends StatelessWidget {
  const KolomAngka({super.key, required this.controller, required this.label, this.galat, this.aktif = true, this.padaUbah, this.bantuan});

  final TextEditingController controller;
  final String label;
  final String? galat;
  final bool aktif;
  final VoidCallback? padaUbah;
  final String? bantuan;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: aktif,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(labelText: label, errorText: galat, helperText: bantuan, helperMaxLines: 3, errorMaxLines: 3),
    onChanged: (_) => padaUbah?.call(),
  );
}

/// Editor teks Markdown dengan pilihan Tulis dan Pratinjau (memakai widget [Konten]).
class EditorMarkdown extends StatefulWidget {
  const EditorMarkdown({super.key, required this.controller, required this.label, required this.maks, this.aktif = true, this.padaUbah, this.minBaris = 4});

  final TextEditingController controller;
  final String label;
  final int maks;
  final bool aktif;
  final VoidCallback? padaUbah;
  final int minBaris;

  @override
  State<EditorMarkdown> createState() => _EditorMarkdownState();
}

class _EditorMarkdownState extends State<EditorMarkdown> {
  bool _pratinjau = false;

  @override
  Widget build(BuildContext context) {
    final pilih = Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      children: [
        ChoiceChip(label: const Text('Tulis'), selected: !_pratinjau, materialTapTargetSize: MaterialTapTargetSize.padded, onSelected: (_) => setState(() => _pratinjau = false)),
        ChoiceChip(label: const Text('Pratinjau'), selected: _pratinjau, materialTapTargetSize: MaterialTapTargetSize.padded, onSelected: (_) => setState(() => _pratinjau = true)),
      ],
    );
    final teks = widget.controller.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pilih,
        const SizedBox(height: Jarak.s2),
        if (!_pratinjau)
          TextField(
            controller: widget.controller,
            enabled: widget.aktif,
            minLines: widget.minBaris,
            maxLines: 14,
            maxLength: widget.maks,
            decoration: InputDecoration(labelText: '${widget.label} (mendukung Markdown)', alignLabelWithHint: true),
            onChanged: (_) {
              widget.padaUbah?.call();
              setState(() {});
            },
          )
        else
          Container(
            padding: const EdgeInsets.all(Jarak.s3),
            decoration: BoxDecoration(color: Colors.white, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garisTegas)),
            child: teks.trim().isEmpty ? Text('Belum ada isi untuk dipratinjau.', style: TextStyle(color: Warna.teksRedup)) : Konten(teks),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Dialog salin program

/// Dialog salin program ke angkatan baru. Mengembalikan id program baru, atau null bila dibatalkan.
Future<String?> dialogSalinProgram(BuildContext context, ProgramBimbel sumber) =>
    showDialog<String>(context: context, builder: (_) => DialogSalinProgram(sumber: sumber));

class DialogSalinProgram extends ConsumerStatefulWidget {
  const DialogSalinProgram({super.key, required this.sumber});

  final ProgramBimbel sumber;

  @override
  ConsumerState<DialogSalinProgram> createState() => _DialogSalinProgramState();
}

class _DialogSalinProgramState extends ConsumerState<DialogSalinProgram> {
  late final TextEditingController _judul;
  String? _mulai;
  String? _galat;
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    final salinan = '${widget.sumber.judul} (salinan)';
    _judul = TextEditingController(text: salinan.length > Kontrak.batasJudulProgramMaks ? salinan.substring(0, Kontrak.batasJudulProgramMaks) : salinan);
    final f = widget.sumber.fase;
    if (f.isNotEmpty && Fase.tanggal(f.first.mulai) != null) _mulai = geserTanggal(f.first.mulai, 364);
  }

  @override
  void dispose() {
    _judul.dispose();
    super.dispose();
  }

  Future<void> _salin() async {
    final judul = _judul.text.trim();
    if (judul.isEmpty || judul.length > Kontrak.batasJudulProgramMaks) {
      setState(() => _galat = 'Judul harus 1 sampai ${Kontrak.batasJudulProgramMaks} karakter.');
      return;
    }
    final mulai = _mulai;
    if (mulai == null || Fase.tanggal(mulai) == null) {
      setState(() => _galat = 'Pilih tanggal mulai fase 1 yang baru.');
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final id = await ref.read(fungsiBimbelProvider).salinProgram(sumberId: widget.sumber.id, judul: judul, mulaiFase1Baru: mulai);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sibuk = false;
          _galat = GalatBimbel.dari(e).pesan;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Salin program'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Semua tanggal digeser mengikuti tanggal mulai fase 1 yang baru. Orang, materi, tautan, dan absen tidak ikut disalin.'),
          const SizedBox(height: Jarak.s4),
          TextField(
            controller: _judul,
            enabled: !_sibuk,
            maxLength: Kontrak.batasJudulProgramMaks,
            decoration: const InputDecoration(labelText: 'Judul program baru'),
          ),
          const SizedBox(height: Jarak.s2),
          TombolTanggal(
            label: 'Mulai fase 1 baru',
            nilai: _mulai,
            aktif: !_sibuk,
            padaPilih: () async {
              final t = await pilihTanggalWib(context, awal: _mulai, bantuan: 'Mulai fase 1 yang baru (WIB)');
              if (t != null && mounted) setState(() => _mulai = t);
            },
          ),
          if (_galat != null) ...[
            const SizedBox(height: Jarak.s3),
            Spanduk(nada: Nada.bahaya, pesan: _galat!, umumkan: true),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _sibuk ? null : () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: _sibuk ? null : _salin, child: Text(_sibuk ? 'Menyalin' : 'Salin')),
    ],
  );
}
