import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/fungsi.dart';
import '../../tema.dart';
import '../../util/waktu.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';

/// Admin yang menolong, dibaca dari akunnya: di sesi peserta hanya tersimpan kode akunnya (A-220).
final _adminProvider = StreamProvider.autoDispose.family<Pengguna?, String>((ref, uid) => ref.watch(repoProvider).pantauPengguna(uid));

/// Bantuan untuk peserta yang mengalami kendala saat tryout, misalnya koneksi putus.
Future<void> bukaDialogDarurat(BuildContext context, {required Ujian ujian, required Sesi sesi}) => showDialog<void>(
  context: context,
  builder: (_) => _DialogDarurat(ujian: ujian, sesi: sesi),
);

class _DialogDarurat extends ConsumerStatefulWidget {
  const _DialogDarurat({required this.ujian, required this.sesi});

  final Ujian ujian;
  final Sesi sesi;

  @override
  ConsumerState<_DialogDarurat> createState() => _DialogDaruratState();
}

class _DialogDaruratState extends ConsumerState<_DialogDarurat> {
  static const _pilihanMenit = [5, 10, 15, 30, 60];

  Sesi get _sesi => widget.sesi;

  late final List<Subtes> _dimulai = widget.ujian.subtes
      .where((s) => _sesi.subtesAktif == s.id || _sesi.subtesSelesai.contains(s.id))
      .toList();
  late String? _subtesId = _sesi.subtesAktif ?? _dimulai.lastOrNull?.id;
  late AksiPengerjaan _aksi = _subtesId == _sesi.subtesAktif ? AksiPengerjaan.tambahWaktu : AksiPengerjaan.bukaUlang;
  int _menit = 10;
  bool _sibuk = false;

  /// Penolakan server. Tampil di dalam dialog, karena pesan bawah tertutup tirai dialog.
  String? _galat;

  String _namaSubtes(String id) => widget.ujian.subtes.where((s) => s.id == id).firstOrNull?.nama ?? id;

  Future<void> _jalankan(DateTime tutup, DateTime sekarang) async {
    final subtesId = _subtesId;
    if (subtesId == null) return;
    if (_aksi == AksiPengerjaan.ulangAwal) {
      final ya = await konfirmasi(
        context,
        judul: 'Ulang subtes dari awal?',
        isi: 'Jawaban ${_sesi.nama} di ${_namaSubtes(subtesId)} dihapus permanen, lalu peserta mengulang dengan waktu penuh.',
        ya: 'Ulang dari awal',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    // Pilihannya masih bisa diganti selagi menunggu; pesannya harus menyebut yang dikirim.
    final (aksi, menit) = (_aksi, _menit);
    try {
      final hasil = await ref
          .read(fungsiProvider)
          .aturPengerjaan(ujianId: widget.ujian.id, uid: _sesi.uid, subtesId: subtesId, aksi: aksi, menit: menit);
      if (!mounted) return;
      tampilkanPesan(
        context,
        _pesanBerhasil(aksi, menit, hasil, tutup, sekarang),
        lama: hasil.menit < menit ? const Duration(seconds: 10) : null,
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sibuk = false;
          _galat = pesanGalat(e);
        });
      }
    }
  }

  /// Menyebut waktu yang benar-benar didapat peserta, bukan yang diminta: batasnya tidak pernah melewati waktu tutup.
  String _pesanBerhasil(AksiPengerjaan aksi, int menit, ({DateTime? batas, int menit}) hasil, DateTime tutup, DateTime sekarang) {
    if (aksi == AksiPengerjaan.ulangAwal) return '${aksi.label} berhasil untuk ${_sesi.nama}.';
    final tambah = aksi == AksiPengerjaan.tambahWaktu;
    if (hasil.menit < menit) {
      return '${tambah ? 'Waktu ${_sesi.nama} hanya bertambah' : 'Subtes ${_sesi.nama} hanya dibuka'} ${hasil.menit} menit karena '
          'tryout ditutup ${_kapan(tutup, sekarang)}. Perpanjang waktu tutup di tab Pengaturan bila perlu lebih.';
    }
    final sampai = hasil.batas == null ? '' : ', sampai ${_kapan(hasil.batas!, sekarang)}';
    return '${tambah ? 'Waktu ${_sesi.nama} ditambah' : 'Subtes ${_sesi.nama} dibuka lagi selama'} ${hasil.menit} menit$sampai.';
  }

  /// "pukul 11.00 WIB", dengan tanggalnya bila bukan hari ini.
  static String _kapan(DateTime t, DateTime sekarang) =>
      DateUtils.isSameDay(keWib(t), keWib(sekarang)) ? 'pukul ${formatJam(t)}' : formatTanggalSingkat(t);

  String _riwayat(RiwayatAdmin r) {
    final aksi = AksiPengerjaan.values.where((a) => a.name == r.aksi).firstOrNull?.label ?? r.aksi;
    final nama = r.olehUid.isEmpty ? r.oleh : ref.watch(_adminProvider(r.olehUid)).value?.nama ?? r.oleh;
    return [
      '$aksi ${_namaSubtes(r.subtesId)}${r.menit > 0 ? ' (${r.menit} menit)' : ''}',
      nama.isEmpty ? 'Admin' : nama,
      if (r.waktu != null) formatTanggalSingkat(r.waktu!),
    ].join(' · ');
  }

  List<Widget> _pilihan(DateTime tutup, DateTime sekarang) => [
    DropdownButtonFormField<String>(
      isExpanded: true,
      style: Theme.of(context).textTheme.bodyLarge,
      initialValue: _subtesId,
      decoration: const InputDecoration(labelText: 'Subtes'),
      items: [
        for (final s in _dimulai) DropdownMenuItem(value: s.id, child: Text(s.nama, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (v) => setState(() {
        _subtesId = v;
        _aksi = v == _sesi.subtesAktif ? AksiPengerjaan.tambahWaktu : AksiPengerjaan.bukaUlang;
      }),
    ),
    const SizedBox(height: 12),
    RadioGroup<AksiPengerjaan>(
      groupValue: _aksi,
      onChanged: (v) => setState(() => _aksi = v ?? _aksi),
      child: Column(
        children: [
          for (final a in AksiPengerjaan.values)
            RadioListTile(value: a, title: Text(a.label), subtitle: Text(a.keterangan), contentPadding: EdgeInsets.zero),
        ],
      ),
    ),
    if (_aksi != AksiPengerjaan.ulangAwal) ...[
      const SizedBox(height: 8),
      DropdownButtonFormField<int>(
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyLarge,
        initialValue: _menit,
        decoration: InputDecoration(labelText: _aksi == AksiPengerjaan.tambahWaktu ? 'Tambahan waktu' : 'Sisa waktu baru'),
        items: [for (final m in _pilihanMenit) DropdownMenuItem(value: m, child: Text('$m menit'))],
        onChanged: (v) => setState(() => _menit = v ?? _menit),
      ),
      const SizedBox(height: 6),
      Text('Tryout ditutup ${_kapan(tutup, sekarang)}.', style: Theme.of(context).textTheme.bodySmall),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    // Dipantau, bukan nilai saat dialog dibuka: tryout bisa ditutup atau diperpanjang selagi dialog terbuka.
    final ujian = ref.watch(ujianProvider(widget.ujian.id)).value ?? widget.ujian;
    final sekarang = ref.watch(detakProvider).value ?? DateTime.now();
    final bisa = _dimulai.isNotEmpty && !ujian.sudahTutup(sekarang);
    return AlertDialog(
      title: Text('Bantu ${_sesi.nama}'),
      content: IsiDialogBergulir(
        lebar: 480,
        galat: bisa ? _galat : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_dimulai.isEmpty)
              const Text('Peserta ini belum memulai subtes apa pun.')
            else if (bisa)
              ..._pilihan(ujian.tutup, sekarang)
            else
              const Spanduk(
                nada: Nada.peringatan,
                umumkan: true,
                pesan: 'Tryout sudah ditutup, jadi peserta tidak bisa dibantu dari sini. Perpanjang waktu tutupnya di tab Pengaturan dulu.',
              ),
            if (_sesi.riwayatAdmin.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Riwayat bantuan', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final r in _sesi.riwayatAdmin.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(_riwayat(r), style: Theme.of(context).textTheme.bodySmall),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
        if (bisa)
          FilledButton(
            onPressed: _sibuk ? null : () => _jalankan(ujian.tutup, sekarang),
            child: _sibuk ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_aksi.label),
          ),
      ],
    );
  }
}
