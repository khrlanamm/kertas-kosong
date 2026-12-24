import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_program.dart' show Fase, ProgramBimbel, StatusProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/fungsi_bimbel.dart' show ItemJadwal;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/jadwal_grid.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../fasilitator/dialog_geser_jadwal.dart' show tampilkanDialogGeserJadwal;
import 'jadwal/editor_sel.dart';
import 'jadwal/grid_fase.dart';
import 'jadwal/isian_cepat.dart';
import 'jadwal/model_jadwal.dart';
import 'jadwal/pindah_langkah.dart';
import 'widget_program.dart' show BarisSimpan, KepalaLangkah, LaporBerubah, WadahBilahSimpan;

/// Batas item per panggilan `aturJadwal` (kontrak bagian 8.3).
const int _batasSekali = 100;

/// Langkah "Jadwal" editor program: grid fase x mapel x kelas. Perubahan dikumpulkan di layar ini (ditandai
/// "Belum disimpan"), lalu "Simpan" mengirim hanya sel yang berubah lewat `kelolaProgram.aturJadwal`.
class LangkahJadwal extends ConsumerStatefulWidget {
  const LangkahJadwal({super.key, required this.programId, this.tepi = false});

  final String programId;

  /// Beri jarak tepi halaman dan kepala langkah (di dalam editor program). Tanpa ini isi menempel ke wadahnya.
  final bool tepi;

  @override
  ConsumerState<LangkahJadwal> createState() => _LangkahJadwalState();
}

class _LangkahJadwalState extends ConsumerState<LangkahJadwal> with LaporBerubah<LangkahJadwal> {
  /// Perubahan lokal per id pertemuan.
  final Map<String, UbahanSel> _ubahan = {};

  /// Peringatan dari server setelah penyimpanan terakhir; dibersihkan saat ada perubahan lokal baru. Yang tampil hanya yang
  /// jamnya masih beririsan.
  List<PeringatanBentrok> _peringatanServer = const [];
  Set<String> _sorot = {};
  int? _faseNo;
  bool _menyimpan = false;
  final Map<String, GlobalKey> _kunci = {};

  GlobalKey _kunciSel(String id) => _kunci.putIfAbsent(id, GlobalKey.new);

  Map<String, Pertemuan> _peta(List<Pertemuan> daftar) => {for (final p in daftar) p.id: p};

  /// Buang perubahan yang sudah sama dengan data server, dan perubahan terkirim yang isi servernya sudah berganti (menjadi
  /// isian itu, atau diubah orang lain lagi sesudahnya).
  void _pangkas(Map<String, Pertemuan> server) {
    _ubahan.removeWhere((id, u) {
      final p = server[id];
      if (p == null) return true;
      return u.tersimpan ? u.waktuBasi(p) || u.judulBasi(p) : !keadaanSel(id, p, u).berubah;
    });
  }

  bool _hanyaBaca(ProgramBimbel p) => p.status == StatusProgram.selesai || p.status == StatusProgram.dihapus;

  void _setUbahan(String id, UbahanSel? ubahan) {
    if (ubahan == null) {
      _ubahan.remove(id);
    } else {
      _ubahan[id] = ubahan;
    }
  }

  Future<void> _ubahSel(ProgramBimbel program, Fase fase, Map<String, Pertemuan> server, String id) async {
    final asli = server[id]!;
    final lama = _ubahan[id];
    final keadaan = keadaanSel(id, asli, lama);
    final hasil = await tampilkanEditorSel(
      context,
      judulDialog: namaSel(program, id),
      fase: faseJadwal(fase),
      rentangFase: teksRentangFase(fase),
      sel: keadaan,
      // Geser dengan alasan hanya untuk jadwal yang sudah tersimpan dan belum diubah di layar ini.
      bolehGeser: asli.terjadwal && asli.selesai != null && lama == null,
      riwayat: asli.riwayatJadwal,
    );
    if (hasil == null || !mounted) return;
    if (hasil.aksi == AksiSel.geser) return _geser(program, asli);
    final dikosongkan = hasil.aksi == AksiSel.terapkan && hasil.mulai == null && keadaan.mulai != null;
    if (dikosongkan && asli.terjadwal && (asli.bukaKe > 0 || asli.absenDibuka)) {
      final ya = await konfirmasi(
        context,
        judul: 'Kosongkan jadwal?',
        isi:
            'Absen pertemuan ini pernah dibuka. Selama jadwalnya kosong, daftar hadir, bonus, dan abstraknya tidak bisa diubah. '
            'Poin yang sudah diberikan tidak berubah.',
        ya: 'Kosongkan',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    final HasilEditorSel(:aksi, :mulai, :selesai, :judul) = hasil;
    setState(() {
      _setUbahan(id, switch (aksi) {
        AksiSel.pakaiTerbaru => pakaiYangTerbaru(asli, lama!, mulai: mulai, selesai: selesai, judul: judul),
        AksiSel.tetapIsian => tetapPakaiIsian(asli, mulai: mulai, selesai: selesai, judul: judul),
        _ => terapkanIsian(asli, lama, mulai: mulai, selesai: selesai, judul: judul),
      });
      _peringatanServer = const [];
    });
  }

  Future<void> _geser(ProgramBimbel program, Pertemuan p) async {
    final hasil = await tampilkanDialogGeserJadwal(context, program: program, pertemuan: p, admin: true);
    if (hasil == null || !mounted) return;
    setState(() => _peringatanServer = hasil.peringatan);
    tampilkanPesan(context, hasil.peringatan.isEmpty ? 'Jadwal digeser.' : 'Jadwal digeser. Periksa peringatan jadwal bertabrakan.');
  }

  Future<void> _isianCepat(ProgramBimbel program, Fase fase, Map<String, Pertemuan> server, List<Slot> slot) async {
    final jadwal = jadwalEfektif(server, {for (final e in _ubahan.entries) e.key: e.value});
    final usulan = await tampilkanIsianCepat(
      context,
      program: program,
      fase: faseJadwal(fase),
      jadwal: jadwal,
      idAda: server.keys.toSet(),
      slot: slot,
    );
    if (usulan == null || usulan.isEmpty || !mounted) return;
    setState(() {
      for (final u in usulan) {
        final id = u.pertemuanId;
        final asli = server[id]!;
        final lama = _ubahan[id];
        _setUbahan(id, terapkanIsian(asli, lama, mulai: u.mulai, selesai: u.selesai, judul: keadaanSel(id, asli, lama).judul));
      }
      _peringatanServer = const [];
    });
    tampilkanPesan(context, '${usulan.length} pertemuan diisi. Tekan "Simpan" untuk menyimpannya.');
  }

  List<String> _idBerubah(Map<String, Pertemuan> server) => [
    for (final e in _ubahan.entries)
      if (keadaanSel(e.key, server[e.key], e.value).berubah) e.key,
  ];

  Future<void> _simpan(ProgramBimbel program, Map<String, Pertemuan> server) async {
    final ids = _idBerubah(server);
    if (ids.isEmpty || _menyimpan) return;
    final bentrok = [for (final id in ids) if (keadaanSel(id, server[id], _ubahan[id]).bentrok.isNotEmpty) id];
    if (bentrok.isNotEmpty) {
      tampilkanPesan(context, '${bentrok.length} sel baru diubah orang lain. Pilih dulu isinya.', galat: true);
      _sorotSel(bentrok);
      return;
    }
    final item = <ItemJadwal>[];
    for (final id in ids) {
      final u = _ubahan[id]!;
      final mulai = u.mulai;
      final selesai = u.selesai;
      if (u.waktuDiubah && mulai != null && selesai != null) {
        final u2 = uraiPertemuan(id);
        final fase = u2 == null ? null : program.faseNomor(u2.fase);
        final galat = fase == null ? null : periksaWaktu(faseJadwal(fase), mulai, selesai);
        if (galat != null) {
          tampilkanPesan(context, '${namaSel(program, id)}: $galat', galat: true);
          setState(() => _sorot = {id});
          return;
        }
      }
      item.add(
        ItemJadwal(
          id: id,
          waktu: u.waktuDiubah ? (mulai: mulai, selesai: selesai) : null,
          judul: u.judulDiubah ? u.judul : null,
          dasar: (
            waktu: u.waktuDiubah ? (mulai: u.dasarMulai, selesai: u.dasarSelesai) : null,
            judul: u.judulDiubah ? u.dasarJudul : null,
          ),
        ),
      );
    }
    setState(() => _menyimpan = true);
    final fungsi = ref.read(fungsiBimbelProvider);
    final peringatan = <PeringatanBentrok>[];
    var diterapkan = 0;
    try {
      for (var i = 0; i < item.length; i += _batasSekali) {
        final potong = item.sublist(i, i + _batasSekali > item.length ? item.length : i + _batasSekali);
        final hasil = await fungsi.aturJadwal(widget.programId, potong);
        diterapkan += hasil.diterapkan;
        peringatan.addAll(hasil.peringatan);
        for (final it in potong) {
          final u = _ubahan[it.id];
          if (u != null) _ubahan[it.id] = u.terkirim;
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _menyimpan = false;
      _peringatanServer = peringatan;
      _pangkas(_peta(ref.read(pertemuanProgramProvider(widget.programId)).value ?? const []));
    });
    tampilkanPesan(
      context,
      peringatan.isEmpty ? 'Jadwal tersimpan ($diterapkan pertemuan).' : 'Jadwal tersimpan ($diterapkan pertemuan). Periksa peringatan jadwal bertabrakan.',
    );
  }

  Future<void> _buang(int jumlah) async {
    final ya = await konfirmasi(
      context,
      judul: 'Buang perubahan?',
      isi: '$jumlah perubahan jadwal yang belum disimpan akan dibuang.',
      ya: 'Buang',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() {
      _ubahan.removeWhere((_, u) => !u.tersimpan);
      _peringatanServer = const [];
      _sorot = {};
    });
  }

  /// Sorot sel [ids], buka fase sel pertamanya, dan gulir ke sana.
  void _sorotSel(List<String> ids) {
    final u = ids.isEmpty ? null : uraiPertemuan(ids.first);
    setState(() {
      _sorot = ids.toSet();
      if (u != null) _faseNo = u.fase;
    });
    SchedulerBinding.instance.addPostFrameCallback((_) {
      for (final id in ids) {
        final ctx = _kunci[id]?.currentContext;
        if (ctx != null && ctx.mounted) {
          tunjukkanDiLayar(ctx, posisi: 0.3);
          break;
        }
      }
    });
  }

  /// Gulirkan isi bila tinggi terbatas (layar sempit dan teks besar tidak boleh meluap); bila editor sudah menggulir
  /// seluruh langkah (tinggi tak terbatas), isi dipakai apa adanya.
  @override
  Widget build(BuildContext context) {
    var isi = _isi(context);
    if (widget.tepi) {
      isi = Lebar(
        maks: 1100,
        padding: EdgeInsets.fromLTRB(Jarak.tepi(context), Jarak.tepi(context), Jarak.tepi(context), 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const KepalaLangkah(), isi]),
      );
    }
    return LayoutBuilder(
      builder: (context, c) => c.hasBoundedHeight ? SingleChildScrollView(padding: const EdgeInsets.only(bottom: Jarak.s6), child: isi) : isi,
    );
  }

  Widget _isi(BuildContext context) {
    final id = widget.programId;
    ref.listen(pertemuanProgramProvider(id), (_, baru) {
      final data = baru.value;
      if (data == null || _ubahan.isEmpty) return;
      setState(() => _pangkas(_peta(data)));
    });
    final program = ref.watch(programBimbelProvider(id));
    final pertemuan = ref.watch(pertemuanProgramProvider(id));
    // Slot yang gagal dimuat bukan "tidak ada slot": tanpa slot, bentrok tentor dan fasilitator tidak terdeteksi. Diberi tahu
    // dengan "Coba lagi" (di bawah), bukan dibiarkan seolah-olah jadwalnya bebas bentrok.
    final slotAsync = ref.watch(slotProgramProvider(id));
    final slot = slotAsync.value ?? const <Slot>[];

    void ulangi() {
      ref.invalidate(programBimbelProvider(id));
      ref.invalidate(pertemuanProgramProvider(id));
    }

    if (program.hasError && !program.hasValue) {
      return PesanGalat(GalatBimbel.dari(program.error!).pesan, ulangi: ulangi);
    }
    if (pertemuan.hasError && !pertemuan.hasValue) {
      return PesanGalat(GalatBimbel.dari(pertemuan.error!).pesan, ulangi: ulangi);
    }
    if (!program.hasValue || !pertemuan.hasValue) return const Padding(padding: EdgeInsets.all(Jarak.s8), child: Memuat(pesan: 'Memuat jadwal...'));
    final p = program.value;
    if (p == null) return const Kosong(ikon: Icons.search_off, judul: 'Program tidak ditemukan', pesan: 'Program ini mungkin sudah dihapus.');
    if (!p.bimbel) {
      return const Kosong(ikon: Icons.event_busy_outlined, judul: 'Jadwal hanya untuk program bimbel', pesan: 'Seminar memakai waktu acara, bukan jadwal pertemuan.');
    }
    if (!p.pertemuanDibuat) {
      return Kosong(
        ikon: Icons.view_agenda_outlined,
        judul: 'Pertemuan belum dibuat',
        pesan: 'Atur kelas, mapel, dan fase di langkah Struktur, lalu buat pertemuannya. Setelah itu jadwalnya bisa diisi di sini.',
        aksi: FilledButton.icon(
          onPressed: () => const PindahLangkahNotification('struktur').dispatch(context),
          icon: const Icon(Icons.arrow_forward),
          label: const Text('Ke langkah Struktur'),
        ),
      );
    }
    final fases = [for (final f in p.fase) if (f.rentangSah) f];
    if (fases.isEmpty) {
      return Kosong(
        ikon: Icons.event_note_outlined,
        judul: 'Fase belum diatur',
        pesan: 'Isi tanggal setiap fase di langkah Struktur dulu.',
        aksi: FilledButton.icon(
          onPressed: () => const PindahLangkahNotification('struktur').dispatch(context),
          icon: const Icon(Icons.arrow_forward),
          label: const Text('Ke langkah Struktur'),
        ),
      );
    }
    final server = _peta(pertemuan.value!);
    final fase = fases.firstWhere((f) => f.no == _faseNo, orElse: () => fases.first);
    final hanyaBaca = _hanyaBaca(p);
    final keadaan = {for (final s in server.keys) s: keadaanSel(s, server[s], _ubahan[s])};
    final jadwal = jadwalEfektif(server, _ubahan);
    final peringatan = _gabung(peringatanLokal(jadwal, slot), masihBentrok(_peringatanServer, jadwal));
    final diLuarFase = idDiLuarFase(jadwal, fases);
    final berubah = _idBerubah(server);
    laporBerubah(berubah.isNotEmpty);
    final papanSorot = _sorot.where(server.containsKey).toSet();
    // Di dalam editor program, Simpan ada di bilah yang menempel di bawah seperti langkah lain, jadi tetap terlihat saat tabelnya
    // digulir (A-207).
    final dalamEditor = WadahBilahSimpan.maybeOf(context) != null;

    final isi = <Widget>[
      _Ringkasan(
        program: p,
        fases: fases,
        fase: fase,
        jadwal: jadwal,
        peringatan: peringatan,
        diLuarFase: diLuarFase,
        padaFase: (no) => setState(() => _faseNo = no),
      ),
      const SizedBox(height: Jarak.s3),
      if (hanyaBaca)
        const Spanduk(ikon: Icons.lock_outline, pesan: 'Program ini sudah selesai atau sedang dihapus, jadi jadwal hanya bisa dibaca.')
      else
        _BarisAksi(
          jumlahBerubah: berubah.length,
          menyimpan: _menyimpan,
          tombolSimpan: !dalamEditor,
          padaSimpan: () => _simpan(p, server),
          padaBuang: () => _buang(berubah.length),
          padaIsianCepat: () => _isianCepat(p, fase, server, slot),
        ),
      if (!hanyaBaca) const SizedBox(height: Jarak.s3),
      if (slotAsync.hasError) ...[
        GalatSebaris(
          'Daftar slot belum bisa dimuat, jadi bentrok tentor dan fasilitator belum diperiksa.',
          ulangi: () => ref.invalidate(slotProgramProvider(id)),
        ),
        const SizedBox(height: Jarak.s3),
      ],
      if (peringatan.isNotEmpty) ...[
        DaftarPeringatan(
          peringatan: peringatan,
          teks: (b) => teksBentrok(b, p, slot),
          padaTekan: (b) => _sorotSel(b.ids),
          sorot: papanSorot,
        ),
        const SizedBox(height: Jarak.s3),
      ],
      const SizedBox(height: Jarak.s1),
      Semantics(
        header: true,
        child: Text('${fase.nama}: ${teksRentangFase(fase)}', style: Theme.of(context).textTheme.titleMedium),
      ),
      const SizedBox(height: Jarak.s3),
      GridFase(
        program: p,
        fase: fase,
        keadaan: keadaan,
        sorot: papanSorot,
        bertabrakan: {for (final b in peringatan) ...b.ids},
        diLuarFase: diLuarFase,
        kunciSel: _kunciSel,
        padaSel: (hanyaBaca || _menyimpan) ? null : (sel) => _ubahSel(p, fase, server, sel),
      ),
      if (dalamEditor) BarisSimpan(berubah: berubah.isNotEmpty, sibuk: _menyimpan, bacaSaja: hanyaBaca, padaSimpan: () => _simpan(p, server)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: isi);
  }

  List<PeringatanBentrok> _gabung(List<PeringatanBentrok> lokal, List<PeringatanBentrok> server) {
    final lihat = <String>{};
    return [
      for (final b in [...lokal, ...server])
        if (lihat.add(kunciBentrok(b))) b,
    ];
  }
}

/// Ringkasan kelengkapan dan pemilih fase. Tombol fase menyebut jumlah bentrok dan jadwal di luar fasenya, supaya fase yang
/// sedang tidak dibuka tetap terlihat bermasalah.
class _Ringkasan extends StatelessWidget {
  const _Ringkasan({
    required this.program,
    required this.fases,
    required this.fase,
    required this.jadwal,
    required this.peringatan,
    required this.diLuarFase,
    required this.padaFase,
  });

  final ProgramBimbel program;
  final List<Fase> fases;
  final Fase fase;
  final List<JadwalPertemuan> jadwal;
  final List<PeringatanBentrok> peringatan;
  final Set<String> diLuarFase;
  final void Function(int no) padaFase;

  static bool _diFase(String id, int no) => uraiPertemuan(id)?.fase == no;

  KelengkapanJadwal _hitung(int no) => ringkasanKelengkapan([for (final j in jadwal) if (_diFase(j.pertemuanId, no)) j]);

  /// ", 3 bentrok, 2 di luar fase"; kosong bila fase [no] beres.
  String _masalah(int no) {
    final bentrok = peringatan.where((b) => b.ids.any((id) => _diFase(id, no))).length;
    final luar = diLuarFase.where((id) => _diFase(id, no)).length;
    return '${bentrok > 0 ? ', $bentrok bentrok' : ''}${luar > 0 ? ', $luar di luar fase' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final semua = ringkasanKelengkapan(jadwal);
    final lengkap = semua.total > 0 && semua.terisi == semua.total;
    final nada = lengkap ? Nada.sukses : Nada.peringatan;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(lengkap ? Icons.check_circle_outline : Icons.pending_outlined, color: nada.ikon),
                const SizedBox(width: Jarak.s2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      semua.total == 0
                          ? 'Belum ada pertemuan.'
                          : '${semua.terisi} dari ${semua.total} pertemuan sudah berjadwal${lengkap ? '. Lengkap.' : '.'}',
                      key: const Key('ringkasan-jadwal'),
                      style: tema.titleSmall,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Jarak.s3),
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              children: [
                for (final f in fases)
                  Builder(
                    builder: (context) {
                      final k = _hitung(f.no);
                      final masalah = _masalah(f.no);
                      return ChoiceChip(
                        key: Key('fase-${f.no}'),
                        selected: f.no == fase.no,
                        onSelected: (_) => padaFase(f.no),
                        // Turun baris di ponsel dengan teks besar: bawaan chip memotong labelnya.
                        label: Text('${f.nama} (${k.terisi}/${k.total}$masalah)', softWrap: true, maxLines: 5),
                        tooltip: 'Buka ${f.nama}: ${k.terisi} dari ${k.total} berjadwal$masalah',
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BarisAksi extends StatelessWidget {
  const _BarisAksi({
    required this.jumlahBerubah,
    required this.menyimpan,
    required this.tombolSimpan,
    required this.padaSimpan,
    required this.padaBuang,
    required this.padaIsianCepat,
  });

  final int jumlahBerubah;
  final bool menyimpan;

  /// False di dalam editor program: tombolnya ada di bilah bawah, dan jumlah perubahannya disebut di label.
  final bool tombolSimpan;
  final VoidCallback padaSimpan;
  final VoidCallback padaBuang;
  final VoidCallback padaIsianCepat;

  @override
  Widget build(BuildContext context) {
    final ada = jumlahBerubah > 0;
    final minimal = const Size(48, 48);
    return Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (tombolSimpan)
          FilledButton.icon(
            key: const Key('simpan-jadwal'),
            style: FilledButton.styleFrom(minimumSize: minimal),
            onPressed: (ada && !menyimpan) ? padaSimpan : null,
            icon: menyimpan
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(menyimpan ? 'Menyimpan...' : (ada ? 'Simpan ($jumlahBerubah perubahan)' : 'Simpan')),
          ),
        OutlinedButton.icon(
          key: const Key('isian-cepat'),
          style: OutlinedButton.styleFrom(minimumSize: minimal),
          onPressed: menyimpan ? null : padaIsianCepat,
          icon: const Icon(Icons.auto_fix_high_outlined),
          label: const Text('Isian cepat'),
        ),
        if (ada)
          TextButton(
            key: const Key('buang-perubahan'),
            style: TextButton.styleFrom(minimumSize: minimal),
            onPressed: menyimpan ? null : padaBuang,
            child: const Text('Buang perubahan'),
          ),
        if (ada) Label(tombolSimpan ? 'Belum disimpan' : '$jumlahBerubah perubahan belum disimpan', nada: Nada.peringatan),
      ],
    );
  }
}

