import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../../tema.dart';
import '../../../../util/bimbel/jadwal_grid.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart' show Label;
import 'kerangka_dialog.dart';
import 'model_jadwal.dart';
import 'pemilih_waktu.dart';

/// Tiga alat isian cepat. Hasilnya hanya usulan: baru berlaku di grid setelah admin menekan "Terapkan", dan baru
/// dikirim ke server setelah "Simpan".
enum AlatCepat {
  berurutan('Berurutan'),
  salin('Salin dari fase lain'),
  samakan('Samakan kelas');

  const AlatCepat(this.label);

  final String label;
}

/// Buka dialog isian cepat untuk [fase]. Mengembalikan usulan yang diterapkan, atau null bila dibatalkan.
///
/// [jadwal] adalah jadwal efektif semua pertemuan (termasuk perubahan lokal). [idAda] adalah id pertemuan yang
/// dokumennya ada; usulan untuk id lain dilaporkan dan tidak diterapkan. [slot] untuk menyebut bentrok pengajar di pratinjau.
Future<List<UsulanJadwal>?> tampilkanIsianCepat(
  BuildContext context, {
  required ProgramBimbel program,
  required FaseJadwal fase,
  required List<JadwalPertemuan> jadwal,
  required Set<String> idAda,
  required List<Slot> slot,
}) => showDialog<List<UsulanJadwal>>(
  context: context,
  builder: (_) => _IsianCepat(program: program, fase: fase, jadwal: jadwal, idAda: idAda, slot: slot),
);

class _IsianCepat extends ConsumerStatefulWidget {
  const _IsianCepat({required this.program, required this.fase, required this.jadwal, required this.idAda, required this.slot});

  final ProgramBimbel program;
  final FaseJadwal fase;
  final List<JadwalPertemuan> jadwal;
  final Set<String> idAda;
  final List<Slot> slot;

  @override
  ConsumerState<_IsianCepat> createState() => _IsianCepatState();
}

class _IsianCepatState extends ConsumerState<_IsianCepat> {
  AlatCepat _alat = AlatCepat.berurutan;
  HasilUsulan? _hasil;
  String? _galat;

  // Berurutan.
  late DateTime _tanggalAwal = tanggalDariTeks(widget.fase.mulai);
  TimeOfDay _jamMulai = const TimeOfDay(hour: 8, minute: 0);
  final TextEditingController _durasi = TextEditingController(text: '120');
  final List<DateTime> _libur = [];

  // Salin.
  int? _faseSumber;
  final TextEditingController _geser = TextEditingController();

  // Samakan.
  String? _kelasSumber;
  String? _kelasTujuan;
  final TextEditingController _selisihMenit = TextEditingController();

  /// Selisih sudah diketik admin, jadi tidak lagi mengikuti kelas sumber.
  bool _selisihDiketik = false;
  bool _semuaFase = false;

  List<FaseJadwal> get _semuaFaseJadwal => [for (final f in widget.program.fase) if (f.rentangSah) faseJadwal(f)];
  List<FaseJadwal> get _faseLain => [for (final f in _semuaFaseJadwal) if (f.no != widget.fase.no) f];
  List<String> get _kelas => widget.program.kelas;

  @override
  void initState() {
    super.initState();
    final lain = _faseLain;
    if (lain.isNotEmpty) {
      _faseSumber = lain.first.no;
      _geser.text = '${selisihHariFase(lain.first, widget.fase)}';
    }
    if (_kelas.length >= 2) {
      _kelasSumber = _kelas[0];
      _kelasTujuan = _kelas[1];
    }
    _selisihMenit.text = '${_selisihBawaan()}';
  }

  /// Lama (menit) pertemuan pertama kelas sumber di fase ini, atau 0 bila belum ada yang berjadwal. Dengan selisih itu kelas
  /// tujuan mulai saat kelas sumber selesai, jadi fasilitator yang memegang keduanya tidak bentrok.
  int _selisihBawaan() {
    DateTime? pertama;
    var menit = 0;
    for (final j in _jadwalFase(widget.fase.no)) {
      final (mulai, selesai) = (j.mulai, j.selesai);
      if (mulai == null || selesai == null || uraiPertemuan(j.pertemuanId)?.kelas != _kelasSumber) continue;
      if (pertama != null && !mulai.isBefore(pertama)) continue;
      pertama = mulai;
      menit = selesai.difference(mulai).inMinutes;
    }
    return menit;
  }

  @override
  void dispose() {
    _durasi.dispose();
    _geser.dispose();
    _selisihMenit.dispose();
    super.dispose();
  }

  bool _alatTersedia(AlatCepat a) => switch (a) {
    AlatCepat.berurutan => true,
    AlatCepat.salin => _faseLain.isNotEmpty,
    AlatCepat.samakan => _kelas.length >= 2,
  };

  void _ubah(VoidCallback f) => setState(() {
    f();
    _hasil = null;
    _galat = null;
  });

  FaseJadwal? _faseNo(int? no) {
    for (final f in _semuaFaseJadwal) {
      if (f.no == no) return f;
    }
    return null;
  }

  Future<void> _tambahLibur() async {
    final f = widget.fase;
    final t = await ref.read(pemilihWaktuProvider).pilihTanggal(
      context,
      pertama: tanggalDariTeks(f.mulai),
      terakhir: tanggalDariTeks(f.selesai),
      awal: tanggalDariTeks(f.mulai),
      bantuan: 'Hari libur',
    );
    if (t == null || !mounted) return;
    if (_libur.any((d) => d == t)) return;
    _ubah(() => _libur
      ..add(t)
      ..sort());
  }

  Future<void> _pilihTanggalAwal() async {
    final f = widget.fase;
    final t = await ref.read(pemilihWaktuProvider).pilihTanggal(
      context,
      pertama: tanggalDariTeks(f.mulai),
      terakhir: tanggalDariTeks(f.selesai),
      awal: _tanggalAwal,
      bantuan: 'Tanggal awal',
    );
    if (t != null && mounted) _ubah(() => _tanggalAwal = t);
  }

  Future<void> _pilihJamMulai() async {
    final j = await ref.read(pemilihWaktuProvider).pilihJam(context, awal: _jamMulai, bantuan: 'Jam mulai (WIB)');
    if (j != null && mounted) _ubah(() => _jamMulai = j);
  }

  String _teksTanggalKey(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  List<JadwalPertemuan> _jadwalFase(int no) => [
    for (final j in widget.jadwal)
      if (uraiPertemuan(j.pertemuanId)?.fase == no) j,
  ];

  void _hitung() {
    try {
      final HasilUsulan hasil;
      switch (_alat) {
        case AlatCepat.berurutan:
          final menit = int.tryParse(_durasi.text.trim());
          if (menit == null || menit < Kontrak.batasDurasiPertemuanMinMenit || menit > Kontrak.batasDurasiPertemuanMaksMenit) {
            throw const FormatException('Durasi harus 15 menit sampai 6 jam (15 sampai 360 menit).');
          }
          final mapelAda = [
            for (final m in widget.program.mapel)
              if (_kelas.any((k) => widget.idAda.contains(idPertemuan(k, m.id, widget.fase.no)))) m.id,
          ];
          hasil = usulanBerurutan(
            fase: widget.fase,
            mapelUrut: mapelAda,
            kelasUrut: _kelas,
            tanggalAwal: _teksTanggalKey(_tanggalAwal),
            jamMulai: _jamMulai,
            durasiMenit: menit,
            hariLibur: [for (final d in _libur) _teksTanggalKey(d)],
          );
        case AlatCepat.salin:
          final sumber = _faseNo(_faseSumber);
          final geser = int.tryParse(_geser.text.trim());
          if (sumber == null) throw const FormatException('Pilih fase sumber.');
          if (geser == null) throw const FormatException('Isi jumlah hari dengan angka bulat, misalnya 14.');
          hasil = usulanSalinDariFase(
            jadwalSumber: _jadwalFase(sumber.no),
            faseSumber: sumber,
            faseTujuan: widget.fase,
            geserHari: geser,
          );
        case AlatCepat.samakan:
          final menit = int.tryParse(_selisihMenit.text.trim());
          if (menit == null) throw const FormatException('Isi selisih menit dengan angka bulat, misalnya 0.');
          final a = _kelasSumber;
          final b = _kelasTujuan;
          if (a == null || b == null || a == b) throw const FormatException('Pilih dua kelas yang berbeda.');
          hasil = usulanSamakan(
            jadwalKelasA: _semuaFase ? widget.jadwal : _jadwalFase(widget.fase.no),
            kelasSumber: a,
            kelasTujuan: b,
            selisihMenit: menit,
            fase: _semuaFaseJadwal,
          );
      }
      setState(() {
        _hasil = hasil;
        _galat = null;
      });
    } on FormatException catch (e) {
      setState(() {
        _hasil = null;
        _galat = e.message;
      });
    } on ArgumentError {
      setState(() {
        _hasil = null;
        _galat = 'Isian belum sah. Periksa tanggal, jam, dan durasi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    final bisaTerapkan = hasil != null && hasil.usulan.any((u) => widget.idAda.contains(u.pertemuanId));
    return KerangkaDialog(
      judul: 'Isian cepat: ${widget.fase.nama}',
      subjudul: 'Hasilnya ditampilkan dulu sebagai pratinjau. Belum ada yang tersimpan sebelum kamu menekan "Simpan".',
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s1,
            children: [
              for (final a in AlatCepat.values)
                ChoiceChip(
                  label: Text(a.label),
                  selected: _alat == a,
                  onSelected: _alatTersedia(a) ? (_) => _ubah(() => _alat = a) : null,
                ),
            ],
          ),
          const SizedBox(height: Jarak.s4),
          switch (_alat) {
            AlatCepat.berurutan => _formBerurutan(),
            AlatCepat.salin => _formSalin(),
            AlatCepat.samakan => _formSamakan(),
          },
          const SizedBox(height: Jarak.s4),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _hitung,
              icon: const Icon(Icons.preview_outlined),
              label: const Text('Lihat pratinjau'),
            ),
          ),
          if (_galat != null)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, size: 20, color: Warna.salah),
                  const SizedBox(width: Jarak.s2),
                  Expanded(
                    child: Text(_galat!, key: const Key('galat-isian'), style: const TextStyle(color: Warna.salah)),
                  ),
                ],
              ),
            ),
          if (hasil != null) _Pratinjau(program: widget.program, hasil: hasil, jadwal: widget.jadwal, idAda: widget.idAda, slot: widget.slot),
        ],
      ),
      aksi: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: bisaTerapkan
              ? () => Navigator.pop(context, [for (final u in hasil.usulan) if (widget.idAda.contains(u.pertemuanId)) u])
              : null,
          child: const Text('Terapkan'),
        ),
      ],
    );
  }

  Widget _formBerurutan() {
    final kelasTeks = _kelas.isEmpty ? 'kelas' : _kelas.map((k) => 'Kelas $k').join(', lalu ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Satu mapel per hari mulai tanggal awal: $kelasTeks, berurutan tanpa jeda.'),
        const SizedBox(height: Jarak.s3),
        TombolIsian(label: 'Tanggal awal', nilai: teksTanggalKalender(_tanggalAwal), ikon: Icons.event_outlined, padaTekan: _pilihTanggalAwal),
        const SizedBox(height: Jarak.s3),
        TombolIsian(
          label: 'Jam mulai (WIB)',
          nilai: '${_jamMulai.hour.toString().padLeft(2, '0')}.${_jamMulai.minute.toString().padLeft(2, '0')}',
          ikon: Icons.schedule,
          padaTekan: _pilihJamMulai,
        ),
        const SizedBox(height: Jarak.s3),
        TextField(
          controller: _durasi,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Durasi per pertemuan (menit)', helperText: '15 sampai 360 menit'),
          onChanged: (_) => _ubah(() {}),
        ),
        const SizedBox(height: Jarak.s3),
        Text('Hari libur (dilewati)', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: Jarak.s1),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final d in _libur)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Label(teksTanggalKalender(d), nada: Nada.info)),
                  IconButton(
                    tooltip: 'Hapus hari libur ${teksTanggalKalender(d)}',
                    onPressed: () => _ubah(() => _libur.remove(d)),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            OutlinedButton.icon(onPressed: _tambahLibur, icon: const Icon(Icons.add), label: const Text('Tambah hari libur')),
          ],
        ),
      ],
    );
  }

  Widget _formSalin() {
    final lain = _faseLain;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Menyalin jadwal pertemuan yang sudah terisi dari fase lain ke ${widget.fase.nama}. Jam tetap, hanya tanggalnya bergeser.'),
        const SizedBox(height: Jarak.s3),
        DropdownButtonFormField<int>(
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: _faseSumber,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Salin dari'),
          items: [for (final f in lain) DropdownMenuItem(value: f.no, child: Text(f.nama, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => _ubah(() {
            _faseSumber = v;
            final s = _faseNo(v);
            if (s != null) _geser.text = '${selisihHariFase(s, widget.fase)}';
          }),
        ),
        const SizedBox(height: Jarak.s3),
        TextField(
          controller: _geser,
          // Papan angka iPhone tidak punya tanda minus.
          keyboardType: TextInputType.text,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))],
          decoration: const InputDecoration(labelText: 'Geser tanggal (hari)', helperText: 'Bawaan: selisih tanggal mulai kedua fase'),
          onChanged: (_) => _ubah(() {}),
        ),
      ],
    );
  }

  Widget _formSamakan() {
    final kelas = _kelas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Menyalin jadwal satu kelas ke kelas lain untuk mapel yang sama.'),
        const SizedBox(height: Jarak.s3),
        DropdownButtonFormField<String>(
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: _kelasSumber,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Ikuti jadwal kelas'),
          items: [for (final k in kelas) DropdownMenuItem(value: k, child: Text('Kelas $k'))],
          onChanged: (v) => _ubah(() {
            _kelasSumber = v;
            if (!_selisihDiketik) _selisihMenit.text = '${_selisihBawaan()}';
          }),
        ),
        const SizedBox(height: Jarak.s3),
        DropdownButtonFormField<String>(
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: _kelasTujuan,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Isi jadwal kelas'),
          items: [for (final k in kelas) DropdownMenuItem(value: k, child: Text('Kelas $k'))],
          onChanged: (v) => _ubah(() => _kelasTujuan = v),
        ),
        const SizedBox(height: Jarak.s3),
        TextField(
          controller: _selisihMenit,
          // Papan angka iPhone tidak punya tanda minus.
          keyboardType: TextInputType.text,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))],
          decoration: const InputDecoration(
            labelText: 'Selisih waktu (menit)',
            helperText: 'Bawaan: lama satu pertemuan, supaya fasilitator yang memegang kedua kelas tidak bentrok. 0 = jam sama.',
            helperMaxLines: 6,
          ),
          onChanged: (_) => _ubah(() => _selisihDiketik = true),
        ),
        const SizedBox(height: Jarak.s1),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Semua fase'),
          subtitle: Text(_semuaFase ? 'Seluruh fase diikutkan.' : 'Hanya ${widget.fase.nama}.'),
          value: _semuaFase,
          onChanged: (v) => _ubah(() => _semuaFase = v),
        ),
      ],
    );
  }
}

class _Pratinjau extends StatelessWidget {
  const _Pratinjau({required this.program, required this.hasil, required this.jadwal, required this.idAda, required this.slot});

  final ProgramBimbel program;
  final HasilUsulan hasil;
  final List<JadwalPertemuan> jadwal;
  final Set<String> idAda;
  final List<Slot> slot;

  /// Baris bentrok yang disebut; sisanya terlihat di daftar peringatan langkah Jadwal sesudah diterapkan.
  static const int _maksBentrok = 3;

  List<UsulanJadwal> _menurutWaktu(List<UsulanJadwal> usulan) => [...usulan]
    ..sort((a, b) {
      final c = a.mulai.compareTo(b.mulai);
      return c != 0 ? c : namaSel(program, a.pertemuanId).compareTo(namaSel(program, b.pertemuanId));
    });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    // Menurut waktu, bukan menurut kode pertemuannya, supaya urutannya bisa diperiksa sebelum diterapkan.
    final usulan = _menurutWaktu(hasil.usulan);
    final ada = [for (final u in usulan) if (idAda.contains(u.pertemuanId)) u];
    final tanpa = [for (final u in usulan) if (!idAda.contains(u.pertemuanId)) u];
    final sekarang = {for (final j in jadwal) j.pertemuanId: j};
    final diganti = ada.where((u) {
      final j = sekarang[u.pertemuanId];
      return j?.mulai != null && !(samaWaktu(j!.mulai, u.mulai) && samaWaktu(j.selesai, u.selesai));
    }).length;
    final bentrok = bentrokUsulan(jadwal, ada, slot);
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              ada.isEmpty ? 'Tidak ada pertemuan yang bisa diisi.' : '${ada.length} pertemuan akan diisi${diganti > 0 ? ' ($diganti menggantikan jadwal yang ada)' : ''}.',
              key: const Key('ringkasan-pratinjau'),
              style: tema.titleSmall,
            ),
          ),
          const SizedBox(height: Jarak.s2),
          if (bentrok.isNotEmpty) ...[
            Spanduk(
              key: const Key('bentrok-pratinjau'),
              nada: Nada.peringatan,
              umumkan: true,
              judul: 'Ada ${bentrok.length} jadwal yang bertabrakan bila diterapkan.',
              isi: DaftarBentrok(bentrok, program: program, slot: slot, maks: _maksBentrok),
            ),
            const SizedBox(height: Jarak.s2),
          ],
          for (final u in ada)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_outline, size: 18, color: Warna.benar),
                  const SizedBox(width: Jarak.s2),
                  Expanded(child: Text('${namaSel(program, u.pertemuanId)}: ${teksTanggalSel(u.mulai)}, ${teksRentangJam(u.mulai, u.selesai)}')),
                ],
              ),
            ),
          if (hasil.diLuarRentang.isNotEmpty || tanpa.isNotEmpty) ...[
            const SizedBox(height: Jarak.s3),
            Text('Tidak diisi (${hasil.diLuarRentang.length + tanpa.length})', key: const Key('judul-tidak-diisi'), style: tema.titleSmall),
            const SizedBox(height: Jarak.s1),
            for (final u in _menurutWaktu(hasil.diLuarRentang))
              _BarisTidakDiisi(teks: '${namaSel(program, u.pertemuanId)}: ${teksTanggalSel(u.mulai)} jatuh di luar rentang fase.'),
            for (final u in tanpa) _BarisTidakDiisi(teks: '${namaSel(program, u.pertemuanId)}: pertemuan belum dibuat.'),
          ],
        ],
      ),
    );
  }
}

class _BarisTidakDiisi extends StatelessWidget {
  const _BarisTidakDiisi({required this.teks});

  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.warning_amber_rounded, size: 18, color: Warna.raguTeks),
        const SizedBox(width: Jarak.s2),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}
