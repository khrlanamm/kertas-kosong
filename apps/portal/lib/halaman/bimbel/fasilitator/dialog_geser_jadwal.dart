import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_program.dart' show Fase, ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show HasilGeserJadwal;
import '../../../tema.dart';
import '../../../util/bimbel/jadwal_grid.dart';
import '../../../util/bimbel/tautan.dart' show bukanTautanRapat;
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart' show konfirmasi;
import '../admin/jadwal/kerangka_dialog.dart';
import '../admin/jadwal/model_jadwal.dart'
    show bentrokUsulan, faseJadwal, jadwalEfektif, samaWaktu, tanggalDariTeks, teksBentrok, teksRentangFase, teksTanggalKalender;
import '../admin/jadwal/pemilih_waktu.dart';

// Dialog "Geser jadwal" satu pertemuan (kontrak 8.6 `kelolaPresensi.geserJadwal`, A-122): fasilitator slot dari beranda
// fasilitator, admin dari editor sel di langkah Jadwal. Pemeriksaan di sini cermin server supaya kesalahan dan bentrok terlihat
// sebelum dikirim (kabarnya langsung sampai ke seluruh kelas); server tetap memutuskan.

/// Pesan yang sama dengan server (`GALAT_GESER` di `geserJadwalMurni.ts`).
const String pesanGeserAlasanPendek = 'Alasan minimal ${Kontrak.batasGeserAlasanMin} karakter.';
const String pesanGeserTautanRapat = 'Alasan tidak boleh memuat tautan rapat.';
const String pesanGeserSama = 'Jadwal baru sama dengan jadwal sekarang.';
const String pesanGeserLampau = 'Jadwal baru harus setelah sekarang.';
const String pesanGeserRiwayatPenuh = 'Jadwal pertemuan ini sudah digeser ${Kontrak.batasRiwayatJadwalMaks} kali. Hubungi panitia.';

/// Tombol "Geser jadwal" tampil untuk fasilitator (cermin batas server): program belum berakhir, pertemuan terjadwal,
/// absennya belum pernah dibuka, belum ada absen ([jumlahAbsen] 0; null = belum dimuat), dan fase pertemuan belum lewat.
bool bolehGeserFasilitator(ProgramBimbel program, Pertemuan p, DateTime sekarang, {required int? jumlahAbsen}) {
  if (!program.aktif(sekarang) || !p.terjadwal || p.selesai == null) return false;
  if (p.bukaKe > 0 || p.absenDibuka || jumlahAbsen != 0) return false;
  final fase = program.faseNomor(p.fase);
  if (fase == null || !fase.rentangSah) return false;
  return sekarang.isBefore(batasFase(faseJadwal(fase)).akhirEksklusif);
}

/// Buka dialog geser jadwal [pertemuan]. Mengembalikan hasil server terakhir yang tersimpan, null bila tidak ada. [admin]
/// menghapus batas khusus fasilitator (waktu lampau boleh, riwayat penuh membuang entri tertua).
Future<HasilGeserJadwal?> tampilkanDialogGeserJadwal(
  BuildContext context, {
  required ProgramBimbel program,
  required Pertemuan pertemuan,
  required bool admin,
}) => showDialog<HasilGeserJadwal>(
  context: context,
  barrierDismissible: false,
  builder: (_) => DialogGeserJadwal(program: program, pertemuan: pertemuan, admin: admin),
);

class DialogGeserJadwal extends ConsumerStatefulWidget {
  const DialogGeserJadwal({super.key, required this.program, required this.pertemuan, required this.admin});

  final ProgramBimbel program;
  final Pertemuan pertemuan;
  final bool admin;

  @override
  ConsumerState<DialogGeserJadwal> createState() => _DialogGeserJadwalState();
}

class _DialogGeserJadwalState extends ConsumerState<DialogGeserJadwal> {
  final TextEditingController _alasan = TextEditingController();

  /// Jadwal yang tersimpan sekarang: awalnya dari pertemuan, lalu dari geser yang berhasil di dialog ini ("Geser lagi").
  DateTime? _mulaiKini;
  DateTime? _selesaiKini;
  late int _jumlahRiwayat = _p.riwayatJadwal.length;
  DateTime? _tanggal;
  TimeOfDay? _jamMulai;
  TimeOfDay? _jamSelesai;

  /// Jam selesai 00.00 hari berikutnya (batas akhir hari terakhir fase masih sah).
  bool _hariBerikut = false;

  /// Jam selesai sudah dipilih sendiri, jadi tidak lagi mengikuti jam mulai.
  bool _selesaiDipilih = false;
  bool _menyimpan = false;
  String? _galatServer;

  /// Tanggal atau jam sudah dipilih ulang. Sebelum itu isian masih jadwal sekarang, jadi "sama" belum ditampilkan merah.
  bool _diubah = false;

  /// Hasil yang perlu dibaca dulu (ada peringatan); null selama mengisi.
  HasilGeserJadwal? _hasil;

  /// Hasil geser terakhir yang sudah tersimpan. Selalu dikembalikan ke pemanggil, lewat jalan mana pun dialog ditutup.
  HasilGeserJadwal? _hasilTersimpan;

  Pertemuan get _p => widget.pertemuan;
  Fase? get _fase => widget.program.faseNomor(_p.fase);

  @override
  void initState() {
    super.initState();
    _isiDari(_p.mulai, _p.selesai);
    _alasan.addListener(() => setState(() => _galatServer = null));
  }

  /// Jadwal tersimpan sekarang [mulai] sampai [selesai], dan isian berangkat dari sana.
  void _isiDari(DateTime? mulai, DateTime? selesai) {
    _mulaiKini = mulai;
    _selesaiKini = selesai;
    _diubah = false;
    _selesaiDipilih = false;
    if (mulai == null || selesai == null) return;
    final wm = keWib(mulai);
    final ws = keWib(selesai);
    _tanggal = DateTime.utc(wm.year, wm.month, wm.day);
    _jamMulai = TimeOfDay(hour: wm.hour, minute: wm.minute);
    _jamSelesai = TimeOfDay(hour: ws.hour, minute: ws.minute);
    _hariBerikut = DateTime.utc(ws.year, ws.month, ws.day).isAfter(_tanggal!);
  }

  @override
  void dispose() {
    _alasan.dispose();
    super.dispose();
  }

  bool get _lengkap => _tanggal != null && _jamMulai != null && _jamSelesai != null;

  DateTime? get _mulai => _lengkap ? dariWib(_tanggal!, _jamMulai!) : null;

  DateTime? get _selesai {
    if (!_lengkap) return null;
    final t = _hariBerikut ? DateTime.utc(_tanggal!.year, _tanggal!.month, _tanggal!.day + 1) : _tanggal!;
    return dariWib(t, _jamSelesai!);
  }

  bool get _samaDenganKini => samaWaktu(_mulai, _mulaiKini) && samaWaktu(_selesai, _selesaiKini);

  /// Ada isian yang hilang bila dialog ditutup.
  bool get _berubah => !_samaDenganKini || _alasan.text.trim().isNotEmpty;

  /// Galat waktu baru (cermin server); null bila sah atau belum lengkap.
  String? _galatWaktu(DateTime? sekarang) {
    final m = _mulai;
    final s = _selesai;
    final fase = _fase;
    if (m == null || s == null || fase == null) return null;
    final galat = periksaWaktu(faseJadwal(fase), m, s);
    if (galat != null) return galat;
    if (_samaDenganKini) return pesanGeserSama;
    if (sekarang != null && !m.isAfter(sekarang)) return pesanGeserLampau;
    return null;
  }

  /// Galat alasan setelah dipangkas; null bila sah. Kosong tidak ditandai merah (tombol simpan saja yang mati).
  String? get _galatAlasan {
    final a = _alasan.text.trim();
    if (a.isEmpty) return null;
    if (a.length < Kontrak.batasGeserAlasanMin) return pesanGeserAlasanPendek;
    if (!bukanTautanRapat(a)) return pesanGeserTautanRapat;
    return null;
  }

  bool get _riwayatPenuh => !widget.admin && _jumlahRiwayat >= Kontrak.batasRiwayatJadwalMaks;

  String _teksJam(TimeOfDay j) => '${j.hour.toString().padLeft(2, '0')}.${j.minute.toString().padLeft(2, '0')}';

  Future<void> _pilihTanggal(DateTime? sekarang) async {
    final f = _fase!;
    var pertama = tanggalDariTeks(f.mulai);
    final terakhir = tanggalDariTeks(f.selesai);
    if (sekarang != null) {
      // Fasilitator hanya bisa memilih hari ini atau sesudahnya.
      final w = keWib(sekarang);
      final hariIni = DateTime.utc(w.year, w.month, w.day);
      if (hariIni.isAfter(pertama)) pertama = hariIni.isAfter(terakhir) ? terakhir : hariIni;
    }
    final t = await ref.read(pemilihWaktuProvider).pilihTanggal(
      context,
      pertama: pertama,
      terakhir: terakhir,
      awal: _tanggal ?? pertama,
      bantuan: 'Tanggal baru',
    );
    if (t != null && mounted) {
      setState(() {
        _tanggal = t;
        _diubah = true;
        _galatServer = null;
      });
    }
  }

  Future<void> _pilihMulai() async {
    final j = await ref.read(pemilihWaktuProvider).pilihJam(context, awal: _jamMulai ?? const TimeOfDay(hour: 8, minute: 0), bantuan: 'Jam mulai (WIB)');
    if (j != null && mounted) {
      setState(() {
        _jamMulai = j;
        final (mulai, selesai) = (_mulaiKini, _selesaiKini);
        // Memindahkan pertemuan: lamanya tetap, jadi jam selesai ikut bergeser.
        final ikut = _selesaiDipilih || mulai == null || selesai == null ? null : selesaiMengikuti(mulai: j, lama: selesai.difference(mulai));
        if (ikut != null) {
          _jamSelesai = ikut.jam;
          _hariBerikut = ikut.hariBerikut;
        } else if (_jamSelesai?.hour == 0 && _jamSelesai?.minute == 0) {
          _hariBerikut = _tengahMalam(_jamSelesai);
        }
        _diubah = true;
        _galatServer = null;
      });
    }
  }

  /// 00.00 sesudah jam mulai berarti tengah malam di akhir hari itu, dalam urutan memilih apa pun.
  bool _tengahMalam(TimeOfDay? selesai) => selesai?.hour == 0 && selesai?.minute == 0 && _jamMulai != null && (_jamMulai!.hour != 0 || _jamMulai!.minute != 0);

  Future<void> _pilihSelesai() async {
    final j = await ref.read(pemilihWaktuProvider).pilihJam(
      context,
      awal: _jamSelesai ?? _jamMulai ?? const TimeOfDay(hour: 10, minute: 0),
      bantuan: 'Jam selesai (WIB)',
    );
    if (j == null || !mounted) return;
    setState(() {
      _jamSelesai = j;
      _selesaiDipilih = true;
      _hariBerikut = _tengahMalam(j);
      _diubah = true;
      _galatServer = null;
    });
  }

  Future<void> _simpan() async {
    final mulai = _mulai;
    final selesai = _selesai;
    if (mulai == null || selesai == null || _menyimpan) return;
    setState(() {
      _menyimpan = true;
      _galatServer = null;
    });
    try {
      final hasil = await ref.read(fungsiBimbelProvider).geserJadwal(
        programId: widget.program.id,
        pertemuanId: _p.id,
        mulai: mulai,
        selesai: selesai,
        alasan: _alasan.text.trim(),
      );
      if (!mounted) return;
      if (hasil.peringatan.isEmpty && !hasil.sudahAdaAbsen) {
        Navigator.pop(context, hasil);
        return;
      }
      _alasan.clear();
      setState(() {
        _menyimpan = false;
        _hasil = _hasilTersimpan = hasil;
        _isiDari(hasil.mulai ?? mulai, hasil.selesai ?? selesai);
        _jumlahRiwayat++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _menyimpan = false;
        _galatServer = GalatBimbel.dari(e).pesan;
      });
    }
  }

  /// Batal, Tutup, dan tombol mundur. Isian yang belum tersimpan ditanyakan dulu.
  Future<void> _tutup() async {
    if (_berubah) {
      final buang = await konfirmasi(context, judul: 'Buang perubahan?', isi: 'Jadwal baru dan alasannya belum disimpan.', ya: 'Buang', bahaya: true);
      if (!buang || !mounted) return;
    }
    Navigator.pop(context, _hasilTersimpan);
  }

  String get _judul => '${widget.program.namaMapel(_p.mapel)}, kelas ${_p.kelas}';

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    return PopScope(
      canPop: !_menyimpan && !_berubah && _hasilTersimpan == null,
      onPopInvokedWithResult: (sudah, _) {
        if (!sudah && !_menyimpan) unawaited(_tutup());
      },
      child: hasil == null ? _tampilIsian(context) : _tampilHasil(context, hasil),
    );
  }

  Widget _tampilIsian(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    // Dimuat sejak dialog terbuka, untuk memeriksa bentrok sebelum disimpan. Yang belum termuat dilewati: server memeriksanya
    // lagi sesudah tersimpan.
    final pertemuan = ref.watch(pertemuanProgramProvider(widget.program.id)).value ?? const <Pertemuan>[];
    final slot = ref.watch(slotProgramProvider(widget.program.id)).value ?? const <Slot>[];
    // Hanya fasilitator yang terikat jam: admin boleh mencatat jadwal yang sudah lewat.
    final sekarang = widget.admin ? null : ref.watch(sekarangMenitProvider);
    final fase = _fase;
    final galatWaktu = _galatWaktu(sekarang);
    final galatAlasan = _galatAlasan;
    final alasanSah = _alasan.text.trim().length >= Kontrak.batasGeserAlasanMin && galatAlasan == null;
    final m = _mulai;
    final s = _selesai;
    final durasi = (m != null && s != null && s.isAfter(m)) ? formatDurasi(s.difference(m).inSeconds) : null;
    final bentrok = m == null || s == null || galatWaktu != null
        ? const <PeringatanBentrok>[]
        : bentrokUsulan(jadwalEfektif({for (final p in pertemuan) p.id: p}, const {}), [(pertemuanId: _p.id, mulai: m, selesai: s)], slot);
    final bolehSimpan = fase != null && _lengkap && galatWaktu == null && alasanSah && !_riwayatPenuh && !_menyimpan;
    final terkunci = _menyimpan || _riwayatPenuh || fase == null;

    return KerangkaDialog(
      judul: 'Geser jadwal',
      subjudul: _judul,
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_mulaiKini != null && _selesaiKini != null)
            Text('Jadwal sekarang: ${formatRentang(_mulaiKini!, _selesaiKini!)}', key: const Key('geser-jadwal-sekarang')),
          if (fase != null) ...[
            const SizedBox(height: Jarak.s1),
            Text('Jadwal baru harus di dalam ${fase.nama}: ${teksRentangFase(fase)}.', key: const Key('geser-rentang-fase'), style: tema.bodySmall),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: Jarak.s2),
              child: Spanduk(nada: Nada.bahaya, pesan: 'Fase pertemuan ini tidak ditemukan di program. Hubungi panitia.'),
            ),
          if (_riwayatPenuh) const Padding(padding: EdgeInsets.only(top: Jarak.s3), child: Spanduk(nada: Nada.peringatan, pesan: pesanGeserRiwayatPenuh)),
          const SizedBox(height: Jarak.s4),
          TombolIsian(
            label: 'Tanggal baru',
            nilai: _tanggal == null ? null : teksTanggalKalender(_tanggal!),
            ikon: Icons.event_outlined,
            padaTekan: terkunci ? null : () => _pilihTanggal(sekarang),
          ),
          const SizedBox(height: Jarak.s3),
          TombolIsian(
            label: 'Jam mulai (WIB)',
            nilai: _jamMulai == null ? null : _teksJam(_jamMulai!),
            ikon: Icons.schedule,
            padaTekan: terkunci ? null : _pilihMulai,
          ),
          const SizedBox(height: Jarak.s3),
          TombolIsian(
            label: 'Jam selesai (WIB)',
            nilai: _jamSelesai == null ? null : '${_teksJam(_jamSelesai!)}${_hariBerikut ? ' (tengah malam)' : ''}',
            ikon: Icons.schedule,
            padaTekan: terkunci ? null : _pilihSelesai,
          ),
          if (durasi != null) ...[const SizedBox(height: Jarak.s2), Text('Durasi: $durasi', key: const Key('geser-durasi'))],
          if (galatWaktu != null && _diubah) _BarisGalat(galatWaktu, kunci: const Key('geser-galat-waktu')),
          if (bentrok.isNotEmpty) ...[
            const SizedBox(height: Jarak.s3),
            Spanduk(
              key: const Key('geser-bentrok-lokal'),
              nada: Nada.peringatan,
              umumkan: true,
              judul: 'Jam ini bertabrakan',
              isi: _DaftarBentrok(
                bentrok,
                program: widget.program,
                slot: slot,
                penutup: 'Kamu tetap bisa menggeser, tetapi periksa dulu dengan pengajar yang bersangkutan.',
              ),
            ),
          ],
          const SizedBox(height: Jarak.s4),
          TextField(
            key: const Key('geser-alasan'),
            controller: _alasan,
            enabled: !terkunci,
            maxLength: Kontrak.batasGeserAlasanMaks,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Alasan (wajib)',
              hintText: 'Contoh: bentrok dengan ujian sekolah.',
              helperText: 'Minimal ${Kontrak.batasGeserAlasanMin} karakter.',
              helperMaxLines: 2,
              errorText: galatAlasan,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: Jarak.s2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(child: Icon(Icons.visibility_outlined, size: 18, color: Warna.teksRedup)),
              const SizedBox(width: Jarak.s2),
              Expanded(
                child: Text(
                  'Alasan dan jadwal semula bisa dibaca semua akun portal yang sudah terverifikasi, termasuk peserta. '
                  'Jangan tulis data pribadi atau tautan rapat.',
                  key: const Key('geser-catatan-alasan'),
                  style: tema.bodySmall,
                ),
              ),
            ],
          ),
          if (_galatServer != null) _BarisGalat(_galatServer!, kunci: const Key('geser-galat-server')),
        ],
      ),
      aksi: [
        TextButton(onPressed: _menyimpan ? null : _tutup, child: Text(_hasilTersimpan == null ? 'Batal' : 'Tutup')),
        FilledButton(
          key: const Key('geser-simpan'),
          onPressed: bolehSimpan ? _simpan : null,
          child: Text(_menyimpan ? 'Menyimpan...' : (bentrok.isEmpty ? 'Geser jadwal' : 'Tetap geser')),
        ),
      ],
    );
  }

  /// Jadwal tersimpan, tetapi ada yang perlu dibaca: absen yang sudah ada (admin) atau bentrok jadwal.
  Widget _tampilHasil(BuildContext context, HasilGeserJadwal hasil) {
    final slot = ref.watch(slotProgramProvider(widget.program.id)).value ?? const [];
    final m = hasil.mulai;
    final s = hasil.selesai;
    return KerangkaDialog(
      judul: 'Jadwal digeser',
      subjudul: _judul,
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (m != null && s != null) Text('Jadwal baru: ${formatRentang(m, s)}'),
          if (hasil.sudahAdaAbsen) ...[
            const SizedBox(height: Jarak.s3),
            const Spanduk(
              key: Key('geser-sudah-ada-absen'),
              nada: Nada.peringatan,
              pesan: 'Pertemuan ini sudah punya absen atau absennya pernah dibuka. Absen yang sudah masuk tidak berubah; periksa lagi bila perlu.',
            ),
          ],
          if (hasil.peringatan.isNotEmpty) ...[
            const SizedBox(height: Jarak.s3),
            Spanduk(
              key: const Key('geser-peringatan-bentrok'),
              nada: Nada.peringatan,
              judul: 'Jadwal baru bertabrakan',
              isi: _DaftarBentrok(
                hasil.peringatan,
                program: widget.program,
                slot: slot,
                penutup: 'Jadwal tetap tersimpan. Geser lagi atau hubungi panitia bila tabrakan ini perlu dibereskan.',
              ),
            ),
          ],
        ],
      ),
      aksi: [
        if (hasil.peringatan.isNotEmpty) TextButton(onPressed: () => setState(() => _hasil = null), child: const Text('Geser lagi')),
        FilledButton(key: const Key('geser-tutup'), onPressed: _tutup, child: const Text('Tutup')),
      ],
    );
  }
}

/// Kalimat tiap bentrok, lalu [penutup].
class _DaftarBentrok extends StatelessWidget {
  const _DaftarBentrok(this.bentrok, {required this.program, required this.slot, required this.penutup});

  final List<PeringatanBentrok> bentrok;
  final ProgramBimbel program;
  final List<Slot> slot;
  final String penutup;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final b in bentrok) Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: Text(teksBentrok(b, program, slot))),
      const SizedBox(height: Jarak.s2),
      Text(penutup),
    ],
  );
}

class _BarisGalat extends StatelessWidget {
  const _BarisGalat(this.pesan, {required this.kunci});

  final String pesan;
  final Key kunci;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Jarak.s2),
    child: Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(child: Icon(Icons.error_outline, size: 20, color: Warna.salah)),
          const SizedBox(width: Jarak.s2),
          Expanded(child: Text(pesan, key: kunci, style: const TextStyle(color: Warna.salah))),
        ],
      ),
    ),
  );
}
