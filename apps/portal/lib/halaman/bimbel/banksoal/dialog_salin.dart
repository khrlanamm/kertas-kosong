import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider, programAdminProvider;
import '../../../data/model.dart' show Subtes, Ujian;
import '../../../data/providers.dart' show semuaUjianProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../tema.dart';
import '../../../util/saring.dart' show normalCari;
import '../../../util/waktu.dart' show formatTanggal;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../../admin/status_tryout.dart';
import 'modul_bank.dart';
import 'penyedia_bank.dart';
import 'tampilan_bank.dart';

/// Banyak butir paling banyak dalam satu panggilan `salinKeTryout` (kontrak bagian 8.8). Pilihan yang lebih banyak dikirim
/// dalam beberapa panggilan.
const int salinMaksButir = 100;

/// Subtes yang cocok untuk soal bermapel [mapel]: id sama (tryout UTBK memakai id mapel), atau nama sama. Null bila tidak ada.
Subtes? subtesUntukMapel(Ujian ujian, String mapel, String namaMapel) {
  final nama = normalCari(namaMapel);
  return ujian.subtes.where((s) => s.id == mapel).firstOrNull ?? ujian.subtes.where((s) => normalCari(s.nama) == nama).firstOrNull;
}

/// Apakah [subtes] milik mapel [mapel], menurut aturan [subtesUntukMapel].
bool subtesSamaMapel(Subtes subtes, String mapel, String namaMapel) => subtes.id == mapel || normalCari(subtes.nama) == normalCari(namaMapel);

/// Dialog "Salin ke tryout": pilih tryout, periksa subtes tujuan tiap mapel (terisi otomatis), panggil `salinKeTryout` per
/// subtes, lalu tampilkan hasilnya (jumlah disalin dan soal yang dilewati beserta alasannya). [tujuan] mengunci tryout dan
/// subtes (tombol "Ambil dari bank soal" di tryout). [padaKembali] mengganti tombol Batal dengan Kembali, dan dipanggil sebelum
/// jendelanya tertutup. Mengembalikan hasil bila salinan dijalankan, null bila dibatalkan atau ditutup karena alamat berganti.
Future<HasilSalinKeTryout?> bukaDialogSalin(
  BuildContext context,
  List<SoalBernomor> soal, {
  ({Ujian ujian, Subtes subtes})? tujuan,
  VoidCallback? padaKembali,
}) => showDialog<HasilSalinKeTryout>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogSalin(soal: soal, tujuan: tujuan, padaKembali: padaKembali),
);

class _DialogSalin extends ConsumerStatefulWidget {
  const _DialogSalin({required this.soal, required this.tujuan, required this.padaKembali});

  final List<SoalBernomor> soal;
  final ({Ujian ujian, Subtes subtes})? tujuan;
  final VoidCallback? padaKembali;

  @override
  ConsumerState<_DialogSalin> createState() => _DialogSalinState();
}

class _DialogSalinState extends ConsumerState<_DialogSalin> {
  /// Nilai dropdown subtes untuk mapel yang sengaja tidak disalin.
  static const _lewati = '';

  late String? _ujianId = widget.tujuan?.ujian.id;

  /// Subtes pilihan admin per mapel; mapel yang tidak ada di sini memakai [subtesUntukMapel].
  final Map<String, String> _subtes = {};
  bool _sibuk = false;
  String? _galat;

  /// Kiriman yang sudah berhasil ke tryout [_ujianId]. Mencoba lagi setelah gagal di tengah hanya mengirim sisanya.
  int _disalin = 0;
  final List<ButirDilewati> _dilewati = [];
  final Set<String> _terkirim = {};
  HasilSalinKeTryout? _hasil;
  String _judulTujuan = '';

  /// Soal per mapel menurut urutan pilihan.
  late final Map<String, List<SoalBernomor>> _perMapel = () {
    final hasil = <String, List<SoalBernomor>>{};
    for (final s in widget.soal) {
      (hasil[s.butir.mapel] ??= []).add(s);
    }
    return hasil;
  }();

  String _namaMapel(String id) => namaMapelBank(id, ref.read(programAdminProvider).value ?? const <ProgramBimbel>[]);
  String _singkatan(String id) => singkatanMapelBank(id, ref.read(programAdminProvider).value ?? const <ProgramBimbel>[]);

  String? _subtesMapel(Ujian u, String mapel) => widget.tujuan?.subtes.id ?? _subtes[mapel] ?? subtesUntukMapel(u, mapel, _namaMapel(mapel))?.id;

  /// Soal yang belum ada di tryout [u]; sisanya dilewati server. Hanya dipanggil dari `build`.
  Iterable<SoalBernomor> _belumAda(Ujian u, List<SoalBernomor> soal) {
    final isi = ref.watch(bankDiTryoutProvider(u.id));
    return soal.where((s) => !_terkirim.contains(s.id) && !s.adaDi(u.id, isi));
  }

  Future<void> _salin(Ujian u) async {
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    // Status bisa berubah sesudah soal dipilih, dan server menolak satu kiriman penuh karena satu soal yang belum disetujui.
    final layak = {
      for (final s in ref.read(susunanBankProvider).value?.semua ?? widget.soal)
        if (s.jenis == JenisSoal.disetujui) s.id,
    };
    final batal = <ButirDilewati>[];
    try {
      for (final MapEntry(key: mapel, value: soal) in _perMapel.entries) {
        final subtes = _subtesMapel(u, mapel);
        if (subtes == null || subtes == _lewati) continue;
        final id = <String>[];
        for (final s in soal) {
          if (_terkirim.contains(s.id)) continue;
          layak.contains(s.id) ? id.add(s.id) : batal.add(ButirDilewati(id: s.id, alasan: 'Soal ini sudah tidak berstatus disetujui.'));
        }
        for (var i = 0; i < id.length; i += salinMaksButir) {
          final kirim = id.skip(i).take(salinMaksButir).toList();
          final hasil = await ref.read(fungsiBimbelProvider).salinKeTryout(ujianId: u.id, subtesId: subtes, soalIds: kirim);
          _terkirim.addAll(kirim);
          _disalin += hasil.disalin;
          _dilewati.addAll(hasil.dilewati);
        }
      }
      if (!mounted) return;
      setState(() {
        _hasil = HasilSalinKeTryout(disalin: _disalin, dilewati: [..._dilewati, ...batal]);
        _judulTujuan = u.judul;
        _sibuk = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galat = '${_disalin > 0 ? '$_disalin soal sudah disalin, sisanya belum. ' : ''}${GalatBimbel.dari(e).pesan}';
        _sibuk = false;
      });
    }
  }

  String _potongan(String id) {
    final s = widget.soal.where((x) => x.id == id).firstOrNull;
    return s == null ? id : '${_singkatan(s.butir.mapel)} ${s.nomor}. ${potonganSoal(s.butir.soal.teks, maks: 80)}';
  }

  /// Soal yang pernah dipakai di tryout selain [u], mis. "PU 3 (Tryout 1)".
  List<String> _pernahDipakai(Ujian? u, List<Ujian> daftar) {
    final judul = {for (final x in daftar) x.id: x.judul};
    return [
      for (final s in widget.soal)
        if ({
              for (final p in s.dipakai)
                if (p.ujianId != u?.id) judul[p.ujianId] ?? 'tryout lain',
            }
            case final lain when lain.isNotEmpty)
          '${_singkatan(s.butir.mapel)} ${s.nomor} (${lain.join(', ')})',
    ];
  }

  /// Subtes tujuan terkunci yang sebenarnya milik mapel selain [mapel]: soalnya mungkin salah pilih. Subtes buatan sendiri tidak
  /// cocok dengan mapel mana pun, jadi tidak ada pembandingnya.
  bool _mapelLain(String mapel) {
    final tujuan = widget.tujuan;
    if (tujuan == null || subtesSamaMapel(tujuan.subtes, mapel, _namaMapel(mapel))) return false;
    return (ref.read(susunanBankProvider).value?.modul ?? const <ModulBank>[]).any(
      (m) => subtesSamaMapel(tujuan.subtes, m.mapel, _namaMapel(m.mapel)),
    );
  }

  /// Kalimat dan banyak soal yang akan disalin ke [u]; null selama ada mapel yang subtesnya belum dipilih.
  ({String kalimat, int akan})? _rencana(Ujian u) {
    final subtes = {for (final m in _perMapel.keys) m: _subtesMapel(u, m)};
    if (subtes.values.contains(null)) return null;
    final sisa = widget.soal.where((s) => !_terkirim.contains(s.id)).length;
    final belumAda = {for (final MapEntry(key: m, value: s) in _perMapel.entries) m: _belumAda(u, s).length};
    final akan = belumAda.entries.where((e) => subtes[e.key] != _lewati).fold(0, (n, e) => n + e.value);
    return (
      akan: akan,
      kalimat: akan == 0
          ? 'Tidak ada soal yang akan disalin${belumAda.values.every((n) => n == 0) ? ': semuanya sudah ada di tryout ini' : ''}.'
          : akan == sisa
          ? '$akan soal akan disalin.'
          : '$akan dari $sisa soal akan disalin, ${sisa - akan} dilewati.',
    );
  }

  /// Baris pilihan tryout. Judul saja tidak cukup: tryout tahun lalu bisa berjudul sama.
  Widget _pilihanTryout(Ujian u, DateTime sekarang) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(u.judul, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text('${statusTryout(u, sekarang).labelKartu} · mulai ${formatTanggal(u.buka)}', style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );

  /// Satu mapel: subtes tujuan dan isi subtes sesudah disalin.
  Widget _barisMapel(Ujian u, String mapel, List<SoalBernomor> soal) {
    final tema = Theme.of(context).textTheme;
    final id = _subtesMapel(u, mapel);
    final subtes = u.subtes.where((s) => s.id == id).firstOrNull;
    final sudahAda = soal.length - _belumAda(u, soal).length;
    String? isi;
    var lebih = false;
    if (subtes != null) {
      final kini = u.jumlahSoal[subtes.id] ?? 0;
      // Dua mapel bisa menuju subtes yang sama; hitung semuanya.
      final tambah = [
        for (final MapEntry(key: m, value: s) in _perMapel.entries)
          if (_subtesMapel(u, m) == subtes.id) ..._belumAda(u, s),
      ].length;
      lebih = subtes.targetSoal > 0 && kini + tambah > subtes.targetSoal;
      isi =
          'Isi subtes: $kini menjadi ${kini + tambah}${subtes.targetSoal > 0 ? ' dari target ${subtes.targetSoal}' : ''} soal'
          '${lebih ? ', melebihi target' : ''}.';
    }
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${_namaMapel(mapel)}: ${soal.length} soal', style: tema.titleSmall),
          const SizedBox(height: Jarak.s2),
          if (widget.tujuan == null)
            DropdownButtonFormField<String>(
              key: ValueKey('subtes-${u.id}-$mapel'),
              style: tema.bodyLarge,
              initialValue: id == _lewati ? _lewati : subtes?.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Subtes tujuan'),
              items: [
                for (final s in u.subtes)
                  DropdownMenuItem(
                    value: s.id,
                    child: Text(s.label, overflow: TextOverflow.ellipsis),
                  ),
                const DropdownMenuItem(
                  value: _lewati,
                  child: Text('Jangan salin mapel ini', overflow: TextOverflow.ellipsis),
                ),
              ],
              onChanged: _sibuk ? null : (v) => setState(() => _subtes[mapel] = v ?? _lewati),
            )
          else
            Text('Subtes tujuan: ${widget.tujuan!.subtes.label}', style: tema.bodyMedium),
          if (isi != null) ...[const SizedBox(height: Jarak.s1), Text(isi, style: tema.bodySmall?.copyWith(color: lebih ? Warna.raguTeks : null))],
          if (sudahAda > 0) Text('$sudahAda soal sudah ada di tryout ini dan akan dilewati.', style: tema.bodySmall),
          if (_mapelLain(mapel)) ...[
            const SizedBox(height: Jarak.s2),
            _Peringatan('Soal ${_namaMapel(mapel)} akan masuk ke subtes ${widget.tujuan!.subtes.nama}. Pastikan memang itu yang kamu mau.'),
          ],
          if (id != _lewati && subtes == null)
            Text('Tryout ini tidak punya subtes yang sama. Pilih subtesnya.', style: tema.bodySmall?.copyWith(color: Warna.raguTeks)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    if (hasil != null) return _tampilHasil(context, hasil);
    ref.watch(programAdminProvider);
    ref.watch(susunanBankProvider);

    final sekarang = ref.watch(sekarangMenitProvider);
    final ujian = ref.watch(semuaUjianProvider);
    final daftar = ujian.value ?? const <Ujian>[];
    final tujuan = daftar.where((x) => x.id == _ujianId).firstOrNull ?? widget.tujuan?.ujian;
    // Draf dan yang akan datang di atas, yang sudah ditutup paling bawah.
    int banding(Ujian a, Ujian b) {
      final status = statusTryout(a, sekarang).index - statusTryout(b, sekarang).index;
      if (status != 0) return status;
      final buka = b.buka.compareTo(a.buka);
      return buka != 0 ? buka : a.judul.compareTo(b.judul);
    }

    final urut = [...daftar]..sort(banding);
    final pernah = _pernahDipakai(tujuan, daftar);
    final rencana = tujuan == null ? null : _rencana(tujuan);
    final siap = rencana != null && rencana.akan > 0;

    return AlertDialog(
      title: const Text('Salin ke tryout'),
      content: IsiDialogBerkaki(
        lebar: 480,
        kaki: [
          if (rencana != null) Text(rencana.kalimat, style: Theme.of(context).textTheme.titleSmall),
          if (_galat != null) ...[const SizedBox(height: Jarak.s3), Spanduk(nada: Nada.bahaya, pesan: _galat!, umumkan: true)],
          if (_sibuk) ...[const SizedBox(height: Jarak.s3), const LinearProgressIndicator()],
        ],
        isi: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${widget.soal.length} soal dipilih${widget.tujuan == null ? '' : ' untuk ${widget.tujuan!.ujian.judul}'}.'),
            if (widget.tujuan == null) ...[
              const SizedBox(height: Jarak.s4),
              ujian.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(Jarak.s4),
                  child: Memuat(pesan: 'Memuat daftar tryout'),
                ),
                error: (e, _) => PesanGalat('Daftar tryout gagal dimuat.', ulangi: () => ref.invalidate(semuaUjianProvider)),
                data: (u) => u.isEmpty
                    ? const Text('Belum ada tryout. Buat tryout dulu di menu Tryout.')
                    : DropdownButtonFormField<String>(
                        key: const ValueKey('tryout-tujuan'),
                        style: Theme.of(context).textTheme.bodyLarge,
                        initialValue: _ujianId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Tryout tujuan'),
                        itemHeight: null,
                        selectedItemBuilder: (_) => [for (final x in urut) Text(x.judul, maxLines: 1, overflow: TextOverflow.ellipsis)],
                        items: [for (final x in urut) DropdownMenuItem(value: x.id, child: _pilihanTryout(x, sekarang))],
                        onChanged: _sibuk
                            ? null
                            : (v) => setState(() {
                                _ujianId = v;
                                _subtes.clear();
                                _galat = null;
                                _disalin = 0;
                                _dilewati.clear();
                                _terkirim.clear();
                              }),
                      ),
              ),
            ],
            if (tujuan != null) ...[
              for (final MapEntry(key: mapel, value: soal) in _perMapel.entries) _barisMapel(tujuan, mapel, soal),
              if (tujuan.terbit) ...[
                const SizedBox(height: Jarak.s4),
                _Peringatan('${judulSudahTerbit(tujuan, sekarang)}. ${akibatUbahSoal(tujuan, sekarang, tambah: true)}'),
              ],
            ],
            if (pernah.isNotEmpty) ...[
              const SizedBox(height: Jarak.s4),
              _Peringatan(
                '${pernah.length} soal pernah dipakai di tryout lain: ${pernah.take(5).join('; ')}'
                '${pernah.length > 5 ? '; dan ${pernah.length - 5} lagi' : ''}.',
              ),
            ],
            const SizedBox(height: Jarak.s4),
            Text(
              'Gambar di soal disalin otomatis oleh server. Soal yang gambarnya gagal disalin dilewati; '
              'unggah ulang gambarnya di bank soal, lalu salin lagi.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sibuk
              ? null
              : () {
                  widget.padaKembali?.call();
                  Navigator.pop(context);
                },
          child: Text(widget.padaKembali == null ? 'Batal' : 'Kembali'),
        ),
        FilledButton(onPressed: _sibuk || !siap ? null : () => _salin(tujuan!), child: const Text('Salin ke tryout')),
      ],
    );
  }

  Widget _tampilHasil(BuildContext context, HasilSalinKeTryout hasil) {
    final tema = Theme.of(context);
    return AlertDialog(
      title: const Text('Hasil salin'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    hasil.disalin > 0 ? Icons.check_circle_outline : Icons.info_outline,
                    color: hasil.disalin > 0 ? Nada.sukses.ikon : Nada.info.ikon,
                    semanticLabel: 'Hasil',
                  ),
                  const SizedBox(width: Jarak.s2),
                  Expanded(
                    child: Text(
                      '${hasil.disalin} soal disalin ke $_judulTujuan.',
                      style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (hasil.dilewati.isNotEmpty) ...[
                const SizedBox(height: Jarak.s4),
                Text(
                  '${hasil.dilewati.length} soal dilewati',
                  style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: Nada.peringatan.teks),
                ),
                const SizedBox(height: Jarak.s2),
                for (final d in hasil.dilewati)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Jarak.s3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_potongan(d.id), style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        Text(d.alasan.isEmpty ? 'Tidak ada alasan dari server.' : d.alasan, style: tema.textTheme.bodySmall),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context, hasil), child: const Text('Selesai'))],
    );
  }
}

/// Peringatan sebelum menyalin (tryout terbit, soal pernah dipakai).
class _Peringatan extends StatelessWidget {
  const _Peringatan(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Spanduk(nada: Nada.peringatan, labelIkon: 'Peringatan', pesan: teks);
}
