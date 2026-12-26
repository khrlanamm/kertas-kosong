import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model.dart';
import '../../data/olahan_skor.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/fungsi.dart';
import '../../layanan/repo.dart' show maksJejak;
import '../../tema.dart';
import '../../util/csv.dart';
import '../../util/pengawas.dart';
import '../../util/peringkat_tryout.dart';
import '../../util/saring.dart';
import '../../util/unduh.dart';
import '../../util/waktu.dart';
import '../../widget/saringan.dart';
import '../../widget/umum.dart';
import 'dialog_darurat.dart';
import 'kartu_pembahasan.dart';
import 'olahan_skor/kartu_olahan_skor.dart';

/// Saringan peserta di tabel hasil.
enum _SaringHasil {
  semua('Semua', 'semua'),
  belumSelesai('Belum selesai', 'belum-selesai'),
  pelanggaran('Ada pelanggaran', 'pelanggaran');

  const _SaringHasil(this.label, this.kunci);

  final String label;
  final String kunci;

  bool cocok(Ujian u, Sesi s) => switch (this) {
    semua => true,
    belumSelesai => !u.selesaiOleh(s),
    pelanggaran => s.pelanggaran > 0,
  };
}

/// Kolom tabel hasil yang bisa diurutkan, seurut kolomnya: `index` dipakai sebagai indeks kolom DataTable.
enum _Urut { peringkat, nama, skor, benar, pelanggaran }

/// Hasil peserta satu tryout: hitung skor, unduh CSV, dan tabel peserta yang bisa dicari, disaring, dan diurutkan. Kolom "#"
/// selalu peringkat (`peringkatSesiTryout`), apa pun urutan tabel. Kolom yang paling sering dicari di depan dan nilai per subtes
/// paling belakang: tryout tujuh subtes lebih lebar daripada layar laptop.
class TabHasil extends ConsumerStatefulWidget {
  const TabHasil({super.key, required this.ujian});

  final Ujian ujian;

  @override
  ConsumerState<TabHasil> createState() => _TabHasilState();
}

class _TabHasilState extends ConsumerState<TabHasil> {
  bool _menghitung = false;
  bool _menarik = false;
  final _cari = TextEditingController();
  _SaringHasil _saring = _SaringHasil.semua;
  _Urut _urut = _Urut.peringkat;
  bool _naik = true;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
    _cari.clear();
    _saring = _SaringHasil.semua;
  });

  /// Urutkan [sesi] menurut kolom terpilih; seri diurutkan menurut [urutan] peringkatnya.
  List<Sesi> _urutkan(List<Sesi> sesi, Map<String, int> urutan) {
    int nilai(Sesi a, Sesi b) => switch (_urut) {
      _Urut.peringkat => 0,
      _Urut.nama => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()),
      _Urut.benar => (a.hasil.isEmpty ? -1 : a.totalBenar).compareTo(b.hasil.isEmpty ? -1 : b.totalBenar),
      _Urut.skor => (a.skorRata ?? -1).compareTo(b.skorRata ?? -1),
      _Urut.pelanggaran => a.pelanggaran.compareTo(b.pelanggaran),
    };
    return [...sesi]..sort((a, b) {
      final n = nilai(a, b);
      final banding = n != 0 ? n : urutan[a.id]!.compareTo(urutan[b.id]!);
      return _naik ? banding : -banding;
    });
  }

  bool get _irt => widget.ujian.pengaturan.metodeSkor == MetodeSkor.irt;

  /// Teks penjelasan cara skor dihitung (dialog ikon info).
  String _penjelasanSkor() => _irt ? _penjelasanIrt() : _penjelasanBobot();

  String _penjelasanIrt() =>
      '${widget.ujian.pengaturan.hasilSegera ? 'Sebelum skor terbit, tabel menampilkan jumlah benar.' : 'Jumlah benar baru muncul setelah skor diterbitkan, supaya hasil tidak bisa dibaca peserta.'} '
      'Skor meniru cara penilaian UTBK (IRT): dihitung dari pola jawaban semua peserta, dengan rata-rata 500 dan rentang 200-1000. '
      'Subtes yang tidak dikerjakan bernilai 200, dan subtes dengan peserta kurang dari 50 tidak mendapat skor.\n\n'
      'Ini perkiraan, bukan skor resmi SNPMB. Skor membandingkan peserta di tryout ini saja, jadi skor Tryout 1 dan Tryout 2 tidak '
      'bisa dibandingkan langsung. Selisih skor yang kecil tidak banyak berarti.';

  String _penjelasanBobot() =>
      '${widget.ujian.pengaturan.hasilSegera ? 'Sebelum skor dihitung, tabel menampilkan jumlah benar.' : 'Jumlah benar baru muncul setelah tryout ditutup dan skor dihitung, supaya hasil tidak bisa dibaca peserta.'} '
      'Skor berbobot memberi nilai lebih pada soal yang jarang dijawab benar, dengan skala 200-1000 seperti laporan UTBK. '
      'Subtes yang tidak dikerjakan bernilai 200. Ini perkiraan, bukan IRT resmi.';

  Future<void> _jelaskanSkor() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      constraints: batasDialog,
      scrollable: true,
      title: const Text('Cara skor dihitung'),
      content: Text(_penjelasanSkor()),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
    ),
  );

  /// [jumlah] peserta di tabel.
  Future<void> _hitung(OlahanSkor? olahan, int jumlah) async {
    final u = widget.ujian;
    final ya = await konfirmasi(
      context,
      judul: 'Hitung skor?',
      isi: _irt
          ? [
              'Semua jawaban dinilai dengan kunci terbaru, lalu pratinjau skornya muncul di halaman ini. Skor peserta tidak berubah '
                  'sampai kamu menerbitkannya.',
              if (olahan?.keadaan == KeadaanOlahan.ditahan) 'Pratinjau yang sedang ditahan akan diganti, termasuk catatannya.',
              if (olahan?.dariDeveloper ?? false) 'Hasil olahan developer akan diganti dengan hitungan portal.',
            ].join(' ')
          : [
              'Semua jawaban dinilai ulang dengan kunci terbaru, lalu skor berbobot (200-1000) dihitung dari tingkat kesulitan tiap soal.',
              'Skor langsung tampil ke $jumlah peserta, tanpa pratinjau.',
              if (u.skorDihitung != null) 'Skor ${u.skorMetode.label} yang sekarang tampil akan diganti.',
              'Kamu bisa menghitung ulang, misalnya setelah memperbaiki kunci.',
            ].join(' '),
      ya: 'Hitung',
    );
    if (!ya || !mounted) return;
    setState(() => _menghitung = true);
    try {
      final hasil = await ref.read(fungsiProvider).hitungSkor(u.id);
      if (mounted) {
        tampilkanPesan(
          context,
          hasil.pratinjau
              ? 'Pratinjau skor ${hasil.peserta} peserta siap. Periksa dulu, lalu terbitkan.'
              : 'Skor ${hasil.peserta} peserta sudah dihitung.',
        );
      }
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    } finally {
      if (mounted) setState(() => _menghitung = false);
    }
  }

  /// Hanya untuk metode bobot, yang tidak punya kartu pratinjau. Juga untuk skor IRT yang metodenya sudah diganti ke bobot.
  Future<void> _tarik() async {
    final ya = await konfirmasiTarikSkor(context);
    if (!ya || !mounted) return;
    setState(() => _menarik = true);
    try {
      final n = await ref.read(fungsiProvider).tarikSkor(widget.ujian.id);
      if (mounted) tampilkanPesan(context, 'Skor $n peserta ditarik.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    } finally {
      if (mounted) setState(() => _menarik = false);
    }
  }

  String _csv(List<Sesi> sesi, Map<String, int> peringkat) {
    final u = widget.ujian;
    final kepala = [
      'Peringkat',
      'Nama',
      'Sekolah atau kampus',
      'Status',
      for (final s in u.subtes) ...[
        '${s.singkatan.isEmpty ? s.nama : s.singkatan} benar',
        '${s.singkatan.isEmpty ? s.nama : s.singkatan} skor',
      ],
      'Total benar',
      'Skor rata-rata',
      'Pelanggaran',
    ];
    final baris = <List<Object?>>[];
    for (final x in sesi) {
      baris.add([
        peringkat[x.id],
        x.nama,
        x.sekolah,
        u.selesaiOleh(x) ? 'Selesai' : 'Belum selesai',
        for (final s in u.subtes) ...[x.hasil[s.id]?.benar, _desimal(x.hasil[s.id]?.skor)],
        x.hasil.isEmpty ? null : x.totalBenar,
        _desimal(x.skorRata),
        x.pelanggaran,
      ]);
    }
    return barisCsv([kepala, ...baris]);
  }

  /// Berkasnya berpemisah titik koma untuk Excel berbahasa Indonesia, yang hanya membaca koma sebagai desimal.
  static String? _desimal(num? n) => n?.toStringAsFixed(2).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final u = widget.ujian;
    final sesi = ref.watch(sesiUjianProvider(u.id));
    final sekarang = ref.watch(detakProvider).value ?? DateTime.now();
    final tutup = u.sudahTutup(sekarang);
    final olahan = _irt ? ref.watch(olahanSkorProvider(u.id)).value : null;

    return sesi.when(
      loading: () => const Memuat(pesan: 'Memuat hasil'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(sesiUjianProvider(u.id))),
      data: (daftar) {
        final berperingkat = peringkatSesiTryout(daftar);
        final terurut = [for (final p in berperingkat) p.sesi];
        final urutan = {for (final (i, s) in terurut.indexed) s.id: i};
        // Yang belum punya hasil apa pun belum punya peringkat: sebelum skor terbit semuanya akan bernomor 1.
        final peringkat = {
          for (final p in berperingkat)
            if (p.sesi.skorRata != null || p.sesi.hasil.isNotEmpty) p.sesi.id: p.peringkat,
        };
        final selesai = daftar.where(u.selesaiOleh).length;
        final mengerjakan = daftar.where((s) => s.subtesAktif != null).length;
        final cocok = [
          for (final s in terurut)
            if (cocokCari([s.nama, s.sekolah], _cari.text)) s,
        ];
        final tampil = _urutkan(cocok.where((s) => _saring.cocok(u, s)).toList(), urutan);
        void urutkan(_Urut urut, bool naik) => setState(() {
          _urut = urut;
          _naik = naik;
        });
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Satu kelompok supaya di ponsel label tidak sebaris dengan tombol yang jauh lebih tinggi.
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s2,
                  children: [
                    Label('${daftar.length} peserta', warna: Warna.tinta),
                    Label('$selesai selesai', nada: Nada.sukses),
                    if (u.skorDihitung != null)
                      Label(
                        'Skor ${u.skorMetode == MetodeSkor.irt ? 'terbit' : 'dihitung'} ${formatTanggalSingkat(u.skorDihitung!)}',
                        nada: Nada.info,
                      ),
                  ],
                ),
                Tooltip(
                  message: tutup ? '' : 'Bisa dihitung setelah tryout ditutup (${formatTanggalSingkat(u.tutup)}).',
                  child: FilledButton.icon(
                    onPressed: tutup && !_menghitung && !_menarik && daftar.isNotEmpty ? () => _hitung(olahan, daftar.length) : null,
                    icon: _menghitung
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.calculate_outlined),
                    label: Text(u.skorDihitung == null && olahan == null ? 'Hitung skor' : 'Hitung ulang skor'),
                  ),
                ),
                if (!_irt && u.skorDihitung != null)
                  OutlinedButton.icon(
                    onPressed: _menghitung || _menarik ? null : _tarik,
                    icon: _menarik
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.undo),
                    label: const Text('Tarik skor'),
                  ),
                OutlinedButton.icon(
                  onPressed: daftar.isEmpty
                      ? null
                      : () => unduhTeks('hasil-${u.judul.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.csv', _csv(terurut, peringkat), mime: 'text/csv'),
                  icon: const Icon(Icons.download),
                  label: const Text('Unduh CSV'),
                ),
                IconButton(tooltip: 'Cara skor dihitung', icon: const Icon(Icons.info_outline), onPressed: _jelaskanSkor),
              ],
            ),
            const SizedBox(height: 16),
            if (_irt && daftar.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: SizedBox(width: double.infinity, child: KartuOlahanSkor(ujian: u, tutup: tutup, menghitung: _menghitung)),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SizedBox(width: double.infinity, child: KartuPembahasan(ujian: u, tutup: tutup, mengerjakan: mengerjakan)),
              ),
            ),
            const SizedBox(height: 16),
            if (daftar.isEmpty)
              const Kosong(
                ikon: Icons.groups_outlined,
                judul: 'Belum ada peserta',
                pesan: 'Hasil peserta muncul di sini begitu mereka mulai mengerjakan.',
              )
            else ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: KolomCari(key: const ValueKey('cari-hasil'), controller: _cari, label: 'Cari nama atau sekolah', padaUbah: () => setState(() {})),
              ),
              const SizedBox(height: Jarak.s3),
              ChipSaring<_SaringHasil>(
                awalanKunci: 'saring-hasil',
                terpilih: _saring,
                padaPilih: (v) => setState(() => _saring = v),
                pilihan: [for (final f in _SaringHasil.values) PilihanSaring(f, f.label, jumlah: cocok.where((s) => f.cocok(u, s)).length, kunci: f.kunci)],
              ),
              const SizedBox(height: Jarak.s2),
              RingkasanSaring(tampil: tampil.length, total: daftar.length, satuan: 'peserta'),
              if (!tutup && u.pengaturan.pengawasan) ...[
                const SizedBox(height: Jarak.s1),
                Text(
                  'Kolom Pelanggaran baru bertambah setelah subtes dikumpulkan. Untuk peserta yang sedang mengerjakan, ketuk angkanya '
                  'untuk melihat catatan terbaru.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: Jarak.s3),
              if (tampil.isEmpty)
                KosongSaring(padaReset: _reset)
              else
                Card(
                clipBehavior: Clip.antiAlias,
                child: GulirMendatar(
                  child: DataTable(
                    headingRowColor: const WidgetStatePropertyAll(Warna.tintaMuda),
                    sortColumnIndex: _urut.index,
                    sortAscending: _naik,
                    columns: [
                      DataColumn(label: const Text('#'), tooltip: 'Peringkat', onSort: (_, naik) => urutkan(_Urut.peringkat, naik)),
                      DataColumn(label: const Text('Nama'), onSort: (_, naik) => urutkan(_Urut.nama, naik)),
                      DataColumn(label: const Text('Skor'), numeric: true, onSort: (_, naik) => urutkan(_Urut.skor, naik)),
                      DataColumn(label: const Text('Benar'), numeric: true, onSort: (_, naik) => urutkan(_Urut.benar, naik)),
                      DataColumn(label: const Text('Pelanggaran'), numeric: true, onSort: (_, naik) => urutkan(_Urut.pelanggaran, naik)),
                      const DataColumn(label: Text('Sekolah atau kampus')),
                      for (final s in u.subtes) DataColumn(label: Text(s.singkatan.isEmpty ? s.nama : s.singkatan), numeric: true),
                    ],
                    rows: [
                      for (final x in tampil)
                        DataRow(
                          cells: [
                            DataCell(Text('${peringkat[x.id] ?? '-'}')),
                            DataCell(
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Bantu ${x.nama}: tambah waktu, buka ulang, atau ulang subtes',
                                    icon: const Icon(Icons.support_outlined),
                                    onPressed: () => bukaDialogDarurat(context, ujian: u, sesi: x),
                                  ),
                                  Text(x.nama),
                                  if (!u.selesaiOleh(x))
                                    const Padding(
                                      padding: EdgeInsets.only(left: 8),
                                      child: Label('belum selesai', nada: Nada.peringatan),
                                    ),
                                  if (x.subtesAktif != null)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: Label('mengerjakan ${_namaSubtes(x.subtesAktif!)}'),
                                    ),
                                ],
                              ),
                            ),
                            DataCell(Text(x.skorRata == null ? '-' : formatSkor(x.skorRata!, desimal: 2))),
                            DataCell(Text(x.hasil.isEmpty ? '-' : '${x.totalBenar}')),
                            DataCell(
                              // Angkanya dihitung saat subtes dikumpulkan, jadi 0 pada yang sedang mengerjakan belum tentu tanpa catatan.
                              x.pelanggaran == 0 && (x.subtesAktif == null || !u.pengaturan.pengawasan)
                                  ? const Text('0')
                                  : Tooltip(
                                      message: 'Lihat catatan pengawasan',
                                      child: TextButton(
                                        onPressed: () => _rincian(x),
                                        style: x.pelanggaran == 0 ? null : TextButton.styleFrom(foregroundColor: Warna.salah),
                                        child: Text('${x.pelanggaran}'),
                                      ),
                                    ),
                            ),
                            DataCell(Text(x.sekolah)),
                            for (final s in u.subtes) DataCell(Text(_sel(x.hasil[s.id]))),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  String _namaSubtes(String id) {
    final s = widget.ujian.subtes.where((t) => t.id == id).firstOrNull;
    return s == null ? id : (s.singkatan.isEmpty ? s.nama : s.singkatan);
  }

  Future<void> _rincian(Sesi sesi) async {
    final u = widget.ujian;
    final namaSubtes = {for (final s in u.subtes) s.id: s.singkatan.isEmpty ? s.nama : s.singkatan};
    // Dibuat di luar builder: dialog yang dibangun ulang tidak boleh membaca ulang.
    var jejakSesi = ref.read(repoProvider).ambilJejak(sesi.id);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Catatan pengawasan: ${sesi.nama}'),
        content: SizedBox(
          width: 520,
          child: StatefulBuilder(
            builder: (context, segarkan) => FutureBuilder(
            future: jejakSesi,
            builder: (context, snap) {
              if (snap.hasError) {
                return PesanGalat(
                  GalatBimbel.dari(snap.error!).pesan,
                  ulangi: () => segarkan(() => jejakSesi = ref.read(repoProvider).ambilJejak(sesi.id)),
                );
              }
              if (!snap.hasData) return const SizedBox(height: 120, child: Memuat(pesan: 'Memuat catatan'));
              final (:catatan, :penuh) = snap.data!;
              if (catatan.isEmpty && !penuh) return const Text('Tidak ada catatan.');
              return ListView(
                shrinkWrap: true,
                children: [
                  if (penuh)
                    const Padding(padding: EdgeInsets.only(bottom: Jarak.s2), child: Text('Hanya $maksJejak catatan pertama tiap subtes yang disimpan.')),
                  for (final j in catatan)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.warning_amber, color: Warna.ragu),
                      title: Text(labelPelanggaran[j.jenis] ?? j.jenis),
                      subtitle: Text('${namaSubtes[j.subtesId] ?? j.subtesId} · ${formatTanggalJam(j.waktu)}'),
                    ),
                ],
              );
            },
            ),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
      ),
    );
  }

  String _sel(HasilSubtes? h) {
    if (h == null) return '-';
    return h.skor != null ? '${formatSkor(h.skor!)} (${h.benar})' : '${h.benar}/${h.jumlah}';
  }
}
