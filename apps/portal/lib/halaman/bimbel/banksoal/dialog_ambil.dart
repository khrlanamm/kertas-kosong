import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../data/model.dart' show Subtes, Ujian;
import '../../../data/providers.dart' show semuaUjianProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../widget/kotak_nomor.dart';
import '../../../widget/umum.dart';
import '../../admin/editor_soal.dart' show PratinjauSoal;
import 'dialog_salin.dart';
import 'modul_bank.dart';
import 'panel_bank.dart';
import 'penyedia_bank.dart';
import 'tampilan_bank.dart';

const double _lebar = 620;

/// Isi jendela "Ambil dari bank soal" saat Lanjut ditekan: soal terpilih beserta mapel dan filter yang sedang dibuka.
typedef PilihanAmbil = ({List<SoalBernomor> soal, String? mapel, bool hanyaBelum});

/// "Ambil dari bank soal" di tab Subtes & soal: pilih nomor soal yang sudah disetujui, lalu salin ke [subtes] lewat dialog
/// salin yang sama dengan bank soal. Tombol Kembali di dialog salin membuka jendela pilihan lagi dengan pilihan yang sama.
Future<void> bukaAmbilBank(BuildContext context, {required Ujian ujian, required Subtes subtes}) async {
  // Tab soal berganti susunan saat jendela melebar atau layar diputar, dan [context] pembukanya ikut dilepas. Navigator tetap ada.
  final navigator = Navigator.of(context, rootNavigator: true);
  PilihanAmbil? pilihan;
  while (navigator.mounted) {
    final awal = pilihan;
    final baru = await showDialog<PilihanAmbil>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (_) => _DialogAmbil(ujian: ujian, subtes: subtes, awal: awal),
    );
    if (baru == null || baru.soal.isEmpty || !navigator.mounted) return;
    pilihan = baru;
    // Hanya tombol Kembali yang membuka jendela pertama lagi. Back peramban juga menutup jendela salin tanpa hasil, dan halamannya
    // sudah lain.
    final kembali = _Tanda();
    await bukaDialogSalin(navigator.context, baru.soal, tujuan: (ujian: ujian, subtes: subtes), padaKembali: kembali.nyalakan);
    if (!kembali.nyala) return;
  }
}

/// Penanda sekali pakai, sebagai pengganti variabel lokal yang diubah dari closure.
class _Tanda {
  bool nyala = false;
  void nyalakan() => nyala = true;
}

class _DialogAmbil extends ConsumerStatefulWidget {
  const _DialogAmbil({required this.ujian, required this.subtes, required this.awal});

  final Ujian ujian;
  final Subtes subtes;
  final PilihanAmbil? awal;

  @override
  ConsumerState<_DialogAmbil> createState() => _DialogAmbilState();
}

class _DialogAmbilState extends ConsumerState<_DialogAmbil> {
  late String? _mapel = widget.awal?.mapel;
  late bool _hanyaBelum = widget.awal?.hanyaBelum ?? true;
  late final Set<String> _terpilih = {for (final s in widget.awal?.soal ?? const <SoalBernomor>[]) s.id};

  /// Soal yang terakhir diketuk, untuk pratinjau.
  String? _lihat;

  /// Tryout lain yang mencatat pernah memakai [s]. Catatan untuk tryout ini sendiri diabaikan: isinya dibaca langsung.
  int _dipakaiLain(SoalBernomor s) => s.dipakai.where((p) => p.ujianId != widget.ujian.id).length;

  bool _punyaSubtesIni(String mapel, List<ProgramBimbel> program) => subtesSamaMapel(widget.subtes, mapel, namaMapelBank(mapel, program));

  void _ubahPilihan(String id) => setState(() => _terpilih.contains(id) ? _terpilih.remove(id) : _terpilih.add(id));

  Future<void> _lihatLengkap(SoalBernomor s, String namaMapel) async {
    final ubah = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogSoalLengkap(soal: s, namaMapel: namaMapel, terpilih: _terpilih.contains(s.id)),
    );
    if (ubah == true && mounted) _ubahPilihan(s.id);
  }

  /// Cuplikan soal yang terakhir diketuk.
  Widget _cuplikan(ModulBank modul, SoalBernomor s, String namaMapel) {
    final tema = Theme.of(context).textTheme;
    final kelompok = s.butir.kelompok;
    final sebacaan = kelompok.isEmpty
        ? const <int>[]
        : [
            for (final x in modul.soal)
              if (x.id != s.id && x.butir.kelompok == kelompok && x.butir.stimulus?.teks == s.butir.stimulus?.teks) x.nomor,
          ];
    final lain = _dipakaiLain(s);
    return Card(
      color: Warna.tinta50,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s4, Jarak.s1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nomor ${s.nomor} · ${s.butir.tipe.label}', style: tema.titleSmall),
            const SizedBox(height: Jarak.s1),
            Text(potonganSoal(s.butir.soal.teks, maks: 300), maxLines: 3, overflow: TextOverflow.ellipsis, style: tema.bodyMedium),
            if (sebacaan.isNotEmpty) Text('Satu bacaan dengan nomor ${sebacaan.join(', ')}.', style: tema.bodySmall),
            if (lain > 0) Text('Sudah dipakai di $lain tryout lain.', style: tema.bodySmall),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _lihatLengkap(s, namaMapel),
              child: const Text('Lihat soal lengkap'),
            ),
          ],
        ),
      ),
    );
  }

  /// Isi subtes tujuan sesudah [tambah] soal terpilih disalin.
  Widget _jumlahSesudah(Ujian ujian, int tambah) {
    final target = widget.subtes.targetSoal;
    final jadi = (ujian.jumlahSoal[widget.subtes.id] ?? 0) + tambah;
    final lebih = target > 0 && jadi > target;
    return Text(
      'Dengan pilihan ini ${widget.subtes.nama} menjadi $jadi${target > 0 ? ' dari target $target' : ''} soal${lebih ? ', melebihi target' : ''}.',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: lebih ? Warna.raguTeks : null),
    );
  }

  Widget _isi(SusunanBank susunan, List<ProgramBimbel> program, Ujian ujian, List<SoalBernomor> dipilih, bool Function(SoalBernomor) sudahDiSini) {
    final tema = Theme.of(context).textTheme;
    final berisi = [
      for (final m in susunan.modul)
        if (m.jumlah(JenisSoal.disetujui) > 0) m,
    ];
    if (berisi.isEmpty) return const SingleChildScrollView(child: Text('Belum ada soal yang disetujui di bank soal.'));
    // Mapel lain tidak dibuka sendiri: soalnya mudah tersalin ke subtes yang salah.
    final modul = berisi.where((m) => m.mapel == _mapel).firstOrNull ?? berisi.where((m) => _punyaSubtesIni(m.mapel, program)).firstOrNull;
    final disetujui = [
      for (final s in modul?.soal ?? const <SoalBernomor>[])
        if (s.jenis == JenisSoal.disetujui) s,
    ];
    final tampil = [
      for (final s in disetujui)
        if (!sudahDiSini(s) && (!_hanyaBelum || _dipakaiLain(s) == 0 || _terpilih.contains(s.id))) s,
    ];
    final diSini = disetujui.where(sudahDiSini).length;
    final lihat = tampil.where((s) => s.id == _lihat).firstOrNull;
    final target = widget.subtes.targetSoal;
    return IsiDialogBerkaki(
      lebar: _lebar,
      isi: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.subtes.nama} berisi ${ujian.jumlahSoal[widget.subtes.id] ?? 0}${target > 0 ? ' dari target $target' : ''} soal.',
            style: tema.bodyMedium,
          ),
          const SizedBox(height: Jarak.s4),
          DropdownButtonFormField<String>(
            key: const ValueKey('ambil-mapel'),
            style: tema.bodyLarge,
            initialValue: modul?.mapel,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Mapel di bank soal'),
            items: [
              for (final m in berisi)
                DropdownMenuItem(
                  value: m.mapel,
                  child: Text('${namaMapelBank(m.mapel, program)} (${m.jumlah(JenisSoal.disetujui)} disetujui)', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _mapel = v),
          ),
          const SizedBox(height: Jarak.s2),
          if (modul == null)
            Text(
              susunan.modul.any((m) => _punyaSubtesIni(m.mapel, program))
                  ? 'Belum ada soal ${widget.subtes.nama} yang disetujui di bank soal. Pilih mapel lain hanya bila soalnya memang untuk subtes ini.'
                  : 'Nama subtes ini tidak sama dengan mapel mana pun di bank soal. Pilih mapelnya.',
              style: tema.bodyMedium,
            )
          else ...[
            Wrap(
              spacing: Jarak.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(label: const Text('Belum dipakai'), selected: _hanyaBelum, onSelected: (v) => setState(() => _hanyaBelum = v)),
                if (tampil.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _terpilih.addAll([for (final s in tampil) s.id])),
                    child: Text('Pilih semua (${tampil.length})'),
                  ),
                // Selalu tampil: baris ini bisa melipat, dan kisi nomor tidak boleh bergeser saat nomor pertama diketuk.
                TextButton(onPressed: _terpilih.isEmpty ? null : () => setState(_terpilih.clear), child: const Text('Kosongkan')),
              ],
            ),
            const SizedBox(height: Jarak.s3),
            if (tampil.isEmpty)
              Text(
                _hanyaBelum && disetujui.length > diSini
                    ? 'Semua soal mapel ini sudah pernah dipakai. Matikan filter untuk melihatnya.'
                    : 'Tidak ada soal lain di mapel ini.',
                style: tema.bodyMedium,
              )
            else
              KisiNomor(
                anak: [
                  for (final s in tampil)
                    KotakSoalBank(
                      s,
                      key: ValueKey('ambil-${s.id}'),
                      aktif: s.id == _lihat,
                      dicentang: _terpilih.contains(s.id),
                      onTap: () {
                        _lihat = s.id;
                        _ubahPilihan(s.id);
                      },
                    ),
                ],
              ),
            if (diSini > 0) ...[const SizedBox(height: Jarak.s2), Text('$diSini soal mapel ini sudah ada di tryout ini.', style: tema.bodySmall)],
          ],
        ],
      ),
      kaki: [
        if (lihat != null) ...[
          _cuplikan(modul!, lihat, namaMapelBank(modul.mapel, program)),
          if (dipilih.isNotEmpty) const SizedBox(height: Jarak.s3),
        ],
        if (dipilih.isNotEmpty) _jumlahSesudah(ujian, dipilih.length),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
    final data = ref.watch(susunanBankProvider);
    final isi = ref.watch(bankDiTryoutProvider(widget.ujian.id));
    // Isi subtes berubah bila sebagian soal sudah tersalin sebelum Kembali.
    final ujian = ref.watch(semuaUjianProvider).value?.where((u) => u.id == widget.ujian.id).firstOrNull ?? widget.ujian;
    bool sudahDiSini(SoalBernomor s) => s.adaDi(widget.ujian.id, isi);
    // Status soal bisa berubah selagi jendela ini terbuka. Server menolak seluruh kiriman bila satu soal belum disetujui.
    final dipilih = [
      for (final s in data.value?.semua ?? const <SoalBernomor>[])
        if (_terpilih.contains(s.id) && s.jenis == JenisSoal.disetujui && !sudahDiSini(s)) s,
    ];
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s6),
      title: const Text('Ambil dari bank soal'),
      content: SizedBox(
        width: _lebar,
        child: data.when(
          loading: () => const SingleChildScrollView(
            padding: EdgeInsets.all(Jarak.s6),
            child: Memuat(pesan: 'Memuat soal'),
          ),
          error: (e, _) => SingleChildScrollView(child: PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSemuaProvider))),
          data: (susunan) => _isi(susunan, program, ujian, dipilih, sudahDiSini),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: dipilih.isEmpty ? null : () => Navigator.pop<PilihanAmbil>(context, (soal: dipilih, mapel: _mapel, hanyaBelum: _hanyaBelum)),
          child: Text(dipilih.isEmpty ? 'Lanjut' : 'Lanjut (${dipilih.length} soal)'),
        ),
      ],
    );
  }
}

/// Satu soal utuh: bacaan, pilihan jawaban, kunci, dan pembahasan. Mengembalikan true bila pilihannya diubah.
class _DialogSoalLengkap extends StatelessWidget {
  const _DialogSoalLengkap({required this.soal, required this.namaMapel, required this.terpilih});

  final SoalBernomor soal;
  final String namaMapel;
  final bool terpilih;

  @override
  Widget build(BuildContext context) {
    final butir = soal.butir;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s6),
      title: Text('$namaMapel nomor ${soal.nomor}'),
      content: SizedBox(
        width: _lebar,
        child: SingleChildScrollView(
          child: PratinjauSoal.selebarHalaman(soal: butir.soal, stimulus: butir.stimulus?.keStimulus()),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(terpilih ? 'Batalkan pilihan' : 'Pilih soal ini')),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
      ],
    );
  }
}
