import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/batas_tulis.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../tema.dart';
import '../../util/template.dart';
import '../../util/waktu.dart';
import '../../util/teks_soal.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import '../../rute_bimbel/rute_path.dart';
import '../bimbel/banksoal/dialog_ambil.dart';
import 'dialog_stimulus.dart';
import 'kisi_soal_tryout.dart';
import 'status_tryout.dart';

/// Kelola subtes, soal, dan bacaan satu tryout. Layar lebar (>= 1100): daftar subtes di kiri, soal di kanan. Layar sempit:
/// strip chip subtes di atas (jumlah soal/target, ikon bila target belum terpenuhi) dan tombol "Kelola subtes" yang membuka
/// daftar subtes lengkap di lembar bawah, supaya daftar soal langsung terlihat.
class TabSoal extends ConsumerStatefulWidget {
  const TabSoal({super.key, required this.ujian, this.subtesAwal});

  final Ujian ujian;
  final String? subtesAwal;

  @override
  ConsumerState<TabSoal> createState() => _TabSoalState();
}

class _TabSoalState extends ConsumerState<TabSoal> {
  late String? _subtes = widget.subtesAwal;

  Ujian get _u => widget.ujian;

  @override
  void didUpdateWidget(TabSoal lama) {
    super.didUpdateWidget(lama);
    // Tab tidak lagi dibangun ulang saat `?subtes=` berubah (mis. kembali dari editor soal), jadi pilihan diikuti di sini.
    // Null diabaikan: saat editor soal terbuka, query rute ini ikut kosong.
    if (widget.subtesAwal != lama.subtesAwal && widget.subtesAwal != null) _subtes = widget.subtesAwal;
  }

  String? get _terpilih {
    if (_subtes != null && _u.subtes.any((s) => s.id == _subtes)) return _subtes;
    return _u.subtes.isEmpty ? null : _u.subtes.first.id;
  }

  Future<void> _simpanSubtes(List<Subtes> daftar) async {
    try {
      await ref.read(repoProvider).simpanSubtes(_u.id, daftar);
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGagal('Gagal menyimpan subtes', e), galat: true);
    }
  }

  /// Perubahan yang berakibat bagi peserta tryout yang sudah terbit ditanyakan dulu. True bila boleh disimpan.
  Future<bool> _yakinUbahSubtes({bool tambah = false, bool pindah = false, bool durasi = false}) async {
    final akibat = akibatUbahSubtes(_u, ref.read(detakProvider).value ?? DateTime.now(), tambah: tambah, pindah: pindah, durasi: durasi);
    if (akibat == null) return true;
    final ya = await konfirmasi(context, judul: 'Ubah subtes tryout yang sudah terbit?', isi: akibat, ya: 'Simpan');
    return ya && mounted;
  }

  Future<void> _editSubtes([Subtes? lama]) async {
    final hasil = await showDialog<Subtes>(
      context: context,
      builder: (_) => _DialogSubtes(subtes: lama),
    );
    if (hasil == null || !mounted) return;
    if (!await _yakinUbahSubtes(tambah: lama == null, durasi: lama != null && lama.durasiDetik != hasil.durasiDetik)) return;
    final daftar = [..._u.subtes];
    final i = daftar.indexWhere((s) => s.id == hasil.id);
    i >= 0 ? daftar[i] = hasil : daftar.add(hasil);
    await _simpanSubtes(daftar);
    if (mounted) setState(() => _subtes = hasil.id);
  }

  Future<void> _hapusSubtes(Subtes s) async {
    if ((_u.jumlahSoal[s.id] ?? 0) > 0) {
      tampilkanPesan(context, 'Hapus dulu semua soal di ${s.nama}.', galat: true);
      return;
    }
    // Bacaan tanpa subtes tidak bisa dibuka lagi dari layar mana pun, jadi ikut dihapus dan disebut dulu.
    final bacaan = ref.read(stimulusProvider(_u.id)).value?.where((b) => b.subtesId == s.id).map((b) => b.id).toList();
    if (bacaan == null) {
      tampilkanPesan(context, 'Daftar bacaan belum termuat. Coba lagi sebentar.', galat: true);
      return;
    }
    final ya = await konfirmasi(
      context,
      judul: 'Hapus subtes?',
      isi: bacaan.isEmpty
          ? 'Subtes ${s.nama} akan dihapus.'
          : 'Subtes ${s.nama} dan ${bacaan.length} bacaan di dalamnya akan dihapus permanen.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    try {
      await ref.read(repoProvider).hapusSubtes(_u.id, _u.subtes.where((t) => t.id != s.id).toList(), bacaan);
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGagal('Gagal menghapus subtes', e), galat: true);
    }
  }

  Future<void> _pindahSubtes(int i, int arah) async {
    final id = _u.subtes[i].id;
    // Dari daftar terkini, dan null bila tidak ada yang dipindah: subtesnya bisa berubah dari tab lain selagi konfirmasinya terbuka.
    List<Subtes>? dipindah() {
      final daftar = [..._u.subtes];
      final dari = daftar.indexWhere((s) => s.id == id);
      final ke = dari + arah;
      return dari < 0 || ke < 0 || ke >= daftar.length ? null : (daftar..insert(ke, daftar.removeAt(dari)));
    }

    if (dipindah() == null || !await _yakinUbahSubtes(pindah: true)) return;
    if (dipindah() case final daftar?) await _simpanSubtes(daftar);
  }

  /// Lembar bawah berisi daftar subtes lengkap (tambah, ubah, urutkan, hapus) untuk layar sempit. Tryout dipantau langsung
  /// supaya perubahan subtes langsung tampil di lembar yang masih terbuka.
  Future<void> _kelolaSubtes() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (konteks) => Consumer(
      builder: (konteks, ref, _) {
        final u = ref.watch(ujianProvider(_u.id)).value ?? _u;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _DaftarSubtes(
            ujian: u,
            terpilih: _terpilih,
            onPilih: (id) {
              setState(() => _subtes = id);
              Navigator.pop(konteks);
            },
            onTambah: () => _editSubtes(),
            onEdit: _editSubtes,
            onHapus: _hapusSubtes,
            onPindah: _pindahSubtes,
          ),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final soal = ref.watch(soalProvider(_u.id));
    final stimulus = ref.watch(stimulusProvider(_u.id)).value ?? const <Stimulus>[];
    final lebar = MediaQuery.sizeOf(context).width >= 1100;
    final terpilih = _terpilih;

    final isi = soal.when(
      loading: () => const Memuat(pesan: 'Memuat soal'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(soalProvider(_u.id))),
      data: (semua) {
        if (terpilih == null) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Kosong(
              ikon: Icons.view_list,
              judul: 'Belum ada subtes',
              pesan: 'Soal dikelompokkan per subtes. Tambahkan subtes pertama dulu.',
              aksi: FilledButton.icon(onPressed: () => _editSubtes(), icon: const Icon(Icons.add), label: const Text('Tambah subtes')),
            ),
          );
        }
        final subtes = _u.subtes.firstWhere((s) => s.id == terpilih);
        return _DaftarSoal(
          ujian: _u,
          subtes: subtes,
          soal: semua.where((s) => s.subtesId == terpilih).toList(),
          stimulus: stimulus.where((s) => s.subtesId == terpilih).toList(),
        );
      },
    );

    if (lebar) {
      final daftarSubtes = _DaftarSubtes(
        ujian: _u,
        terpilih: terpilih,
        onPilih: (id) => setState(() => _subtes = id),
        onTambah: () => _editSubtes(),
        onEdit: _editSubtes,
        onHapus: _hapusSubtes,
        onPindah: _pindahSubtes,
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 340,
            child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: daftarSubtes),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: isi),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StripSubtes(ujian: _u, terpilih: terpilih, onPilih: (id) => setState(() => _subtes = id), onKelola: _kelolaSubtes),
        const Divider(height: 1),
        Expanded(child: isi),
      ],
    );
  }
}

/// Strip subtes untuk layar sempit: chip per subtes (singkatan dan jumlah soal/target) yang bisa digeser mendatar, tombol
/// "Kelola subtes", dan baris total soal dan durasi.
class _StripSubtes extends StatelessWidget {
  const _StripSubtes({required this.ujian, required this.terpilih, required this.onPilih, required this.onKelola});

  final Ujian ujian;
  final String? terpilih;
  final ValueChanged<String> onPilih;
  final VoidCallback onKelola;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      if (ujian.subtes.isEmpty) Text('Belum ada subtes', style: tema.textTheme.bodyMedium),
                      for (final s in ujian.subtes)
                        Padding(
                          padding: const EdgeInsets.only(right: Jarak.s2),
                          child: _ChipSubtes(subtes: s, jumlah: ujian.jumlahSoal[s.id] ?? 0, terpilih: s.id == terpilih, onPilih: () => onPilih(s.id)),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(tooltip: 'Kelola subtes', icon: const Icon(Icons.tune), onPressed: onKelola),
            ],
          ),
          Text('${ujian.totalSoal} soal · ${formatDurasi(ujian.totalDetik)}', style: tema.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ChipSubtes extends StatelessWidget {
  const _ChipSubtes({required this.subtes, required this.jumlah, required this.terpilih, required this.onPilih});

  final Subtes subtes;
  final int jumlah;
  final bool terpilih;
  final VoidCallback onPilih;

  @override
  Widget build(BuildContext context) {
    final cukup = subtes.targetSoal == 0 || jumlah == subtes.targetSoal;
    final nama = subtes.singkatan.isEmpty ? subtes.nama : subtes.singkatan;
    return Tooltip(
      message: cukup ? subtes.label : '${subtes.label}: jumlah soal belum sesuai target',
      child: ChoiceChip(
        key: ValueKey('chip-subtes-${subtes.id}'),
        avatar: cukup ? null : const Icon(Icons.error_outline, color: Warna.raguTeks),
        showCheckmark: false,
        label: Text('$nama $jumlah${subtes.targetSoal > 0 ? '/${subtes.targetSoal}' : ''}'),
        selected: terpilih,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onSelected: (_) => onPilih(),
      ),
    );
  }
}

class _DaftarSubtes extends StatelessWidget {
  const _DaftarSubtes({
    required this.ujian,
    required this.terpilih,
    required this.onPilih,
    required this.onTambah,
    required this.onEdit,
    required this.onHapus,
    required this.onPindah,
  });

  final Ujian ujian;
  final String? terpilih;
  final ValueChanged<String> onPilih;
  final VoidCallback onTambah;
  final ValueChanged<Subtes> onEdit;
  final ValueChanged<Subtes> onHapus;
  final void Function(int indeks, int arah) onPindah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Subtes', style: tema.textTheme.titleMedium),
            ),
            TextButton.icon(onPressed: onTambah, icon: const Icon(Icons.add), label: const Text('Tambah')),
          ],
        ),
        Text('${ujian.totalSoal} soal · ${formatDurasi(ujian.totalDetik)}', style: tema.textTheme.bodySmall),
        const SizedBox(height: 8),
        for (var i = 0; i < ujian.subtes.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _KartuSubtes(
              subtes: ujian.subtes[i],
              jumlah: ujian.jumlahSoal[ujian.subtes[i].id] ?? 0,
              terpilih: ujian.subtes[i].id == terpilih,
              onTap: () => onPilih(ujian.subtes[i].id),
              onAksi: (aksi) => switch (aksi) {
                'edit' => onEdit(ujian.subtes[i]),
                'naik' => onPindah(i, -1),
                'turun' => onPindah(i, 1),
                'hapus' => onHapus(ujian.subtes[i]),
                _ => null,
              },
            ),
          ),
      ],
    );
  }
}

class _KartuSubtes extends StatelessWidget {
  const _KartuSubtes({required this.subtes, required this.jumlah, required this.terpilih, required this.onTap, required this.onAksi});

  final Subtes subtes;
  final int jumlah;
  final bool terpilih;
  final VoidCallback onTap;
  final ValueChanged<String> onAksi;

  @override
  Widget build(BuildContext context) {
    final cukup = subtes.targetSoal == 0 || jumlah == subtes.targetSoal;
    return Card(
      color: terpilih ? Warna.tintaMuda : Colors.white,
      child: ListTile(
        onTap: onTap,
        title: Text(subtes.label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '$jumlah${subtes.targetSoal > 0 ? '/${subtes.targetSoal}' : ''} soal · ${formatDurasi(subtes.durasiDetik)}',
          style: TextStyle(color: cukup ? null : Warna.raguTeks),
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Aksi subtes',
          onSelected: onAksi,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('Ubah')),
            PopupMenuItem(value: 'naik', child: Text('Pindah ke atas')),
            PopupMenuItem(value: 'turun', child: Text('Pindah ke bawah')),
            PopupMenuItem(value: 'hapus', child: Text('Hapus')),
          ],
        ),
      ),
    );
  }
}

class _DaftarSoal extends ConsumerWidget {
  const _DaftarSoal({required this.ujian, required this.subtes, required this.soal, required this.stimulus});

  final Ujian ujian;
  final Subtes subtes;
  final List<Soal> soal;
  final List<Stimulus> stimulus;

  String get ujianId => ujian.id;

  Future<void> _pindah(BuildContext context, WidgetRef ref, int i, int arah) async {
    final j = i + arah;
    if (j < 0 || j >= soal.length) return;
    final daftar = [...soal];
    final t = daftar[i];
    daftar[i] = daftar[j];
    daftar[j] = t;
    await _coba(context, () => ref.read(repoProvider).aturUrutanSoal(ujianId, daftar), 'Urutan belum tersimpan.');
  }

  /// Kegagalan tanpa pesan terlihat seperti tombol yang rusak. Mengembalikan true bila [aksi] berhasil.
  Future<bool> _coba(BuildContext context, Future<void> Function() aksi, String gagal) async {
    try {
      await aksi();
      return true;
    } catch (e) {
      if (context.mounted) tampilkanPesan(context, '$gagal ${GalatBimbel.dari(e).pesan}', galat: true);
      return false;
    }
  }

  Future<void> _hapus(BuildContext context, WidgetRef ref, Soal s, int nomor) async {
    final sekarang = ref.read(detakProvider).value ?? DateTime.now();
    final ya = await konfirmasi(
      context,
      judul: 'Hapus soal $nomor?',
      isi: ujian.terbit
          ? '${judulSudahTerbit(ujian, sekarang)}. ${akibatUbahSoal(ujian, sekarang, hapus: true)} Soal ini akan dihapus permanen.'
          : 'Soal ini akan dihapus permanen.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !context.mounted) return;
    final repo = ref.read(repoProvider);
    if (!await _coba(context, () => repo.hapusSoal(ujianId, s.id), 'Soal belum terhapus.') || !context.mounted) return;
    await _coba(
      context,
      () => repo.aturUrutanSoal(ujianId, soal.where((x) => x.id != s.id).toList()),
      'Soal terhapus, tetapi urutan soal lain belum dirapikan.',
    );
  }

  Future<void> _hapusStimulus(BuildContext context, WidgetRef ref, Stimulus st) async {
    final dipakai = soal.where((s) => s.stimulusId == st.id).length;
    if (dipakai > 0) {
      tampilkanPesan(context, 'Bacaan ini masih dipakai $dipakai soal.', galat: true);
      return;
    }
    final ya = await konfirmasi(context, judul: 'Hapus bacaan?', isi: '"${st.judulTampil}" akan dihapus.', ya: 'Hapus', bahaya: true);
    if (!ya || !context.mounted) return;
    await _coba(context, () => ref.read(repoProvider).hapusStimulus(ujianId, st.id), 'Bacaan belum terhapus.');
  }

  String _cuplikan(String teks) {
    final polos = polosSoal(teks);
    return polos.length > 140 ? '${polos.substring(0, 140)}...' : polos;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final namaStimulus = {for (final s in stimulus) s.id: s.judulTampil};
    final sekarang = ujian.terbit ? ref.watch(detakProvider).value ?? DateTime.now() : DateTime.now();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(subtes.nama, style: tema.textTheme.titleLarge),
            FilledButton.icon(
              onPressed: () => context.go('/admin/ujian/$ujianId/soal/baru?subtes=${subtes.id}'),
              icon: const Icon(Icons.add),
              label: const Text('Tambah soal'),
            ),
            OutlinedButton.icon(
              onPressed: () => bukaAmbilBank(context, ujian: ujian, subtes: subtes),
              icon: const Icon(Icons.library_add_outlined),
              label: const Text('Ambil dari bank soal'),
            ),
            OutlinedButton.icon(
              onPressed: () => bukaDialogStimulus(context, ref, ujianId: ujianId, subtesId: subtes.id),
              icon: const Icon(Icons.article_outlined),
              label: const Text('Tambah bacaan'),
            ),
          ],
        ),
        if (ujian.terbit) ...[
          const SizedBox(height: 16),
          Spanduk(
            nada: Nada.peringatan,
            judul: judulSudahTerbit(ujian, sekarang),
            pesan: akibatUbahSoal(ujian, sekarang, tambah: true, hapus: true),
          ),
        ],
        if (soal.isNotEmpty) ...[
          const SizedBox(height: 16),
          KisiSoalTryout(soal: soal, padaPilih: (s) => context.go(Rute.adminUjianSoal(ujianId, s.id))),
        ],
        if (stimulus.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Bacaan / stimulus', style: tema.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final st in stimulus)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.article_outlined, color: Warna.tinta),
                title: Text(st.judulTampil),
                subtitle: Text(
                  'Dipakai ${soal.where((s) => s.stimulusId == st.id).length} soal · ${_cuplikan(st.teks)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => bukaDialogStimulus(context, ref, ujianId: ujianId, subtesId: subtes.id, lama: st),
                trailing: IconButton(
                  tooltip: 'Hapus bacaan',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _hapusStimulus(context, ref, st),
                ),
              ),
            ),
        ],
        const SizedBox(height: 16),
        Text(
          'Soal (${soal.length}${subtes.targetSoal > 0 ? '/${subtes.targetSoal}' : ''})',
          style: tema.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (soal.isEmpty)
          const Kosong(
            ikon: Icons.quiz_outlined,
            judul: 'Belum ada soal',
            pesan: 'Tekan "Tambah soal" untuk menulis soal, atau "Ambil dari bank soal" untuk memakai soal yang sudah disetujui.',
          ),
        for (var i = 0; i < soal.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Warna.tintaMuda,
                child: Text('${i + 1}', style: const TextStyle(color: Warna.tintaTua)),
              ),
              title: Text(_cuplikan(soal[i].teks), maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Label(soal[i].tipe.label),
                    if (soal[i].stimulusId != null) Label('Bacaan: ${namaStimulus[soal[i].stimulusId] ?? '?'}', nada: Nada.info),
                    if (soal[i].pembahasan.trim().isEmpty) const Label('Tanpa pembahasan', nada: Nada.peringatan),
                  ],
                ),
              ),
              onTap: () => context.go('/admin/ujian/$ujianId/soal/${soal[i].id}'),
              trailing: PopupMenuButton<String>(
                tooltip: 'Aksi soal',
                onSelected: (a) => switch (a) {
                  'naik' => _pindah(context, ref, i, -1),
                  'turun' => _pindah(context, ref, i, 1),
                  'hapus' => _hapus(context, ref, soal[i], i + 1),
                  _ => null,
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'naik', child: Text('Pindah ke atas')),
                  PopupMenuItem(value: 'turun', child: Text('Pindah ke bawah')),
                  PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                ],
              ),
            ),
          ),
        const SizedBox(height: 40),
      ],
    );
  }
}

class _DialogSubtes extends StatefulWidget {
  const _DialogSubtes({this.subtes});

  final Subtes? subtes;

  @override
  State<_DialogSubtes> createState() => _DialogSubtesState();
}

class _DialogSubtesState extends State<_DialogSubtes> {
  final _form = GlobalKey<FormState>();
  late final _nama = TextEditingController(text: widget.subtes?.nama ?? '');
  late final _singkatan = TextEditingController(text: widget.subtes?.singkatan ?? '');
  late final _durasi = TextEditingController(text: menitDariDetik(widget.subtes?.durasiDetik ?? 1800));
  late final _target = TextEditingController(text: widget.subtes?.targetSoal.toString() ?? '20');

  @override
  void dispose() {
    for (final c in [_nama, _singkatan, _durasi, _target]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Target jumlah soal dari teksnya (0 = tanpa target); null bila tidak masuk akal.
  static int? _jumlah(String v) {
    final n = int.tryParse(v.trim(), radix: 10);
    return n != null && n >= 0 && n <= 200 ? n : null;
  }

  @override
  Widget build(BuildContext context) {
    final durasi = TextFormField(
      controller: _durasi,
      decoration: const InputDecoration(labelText: 'Durasi (menit)', hintText: 'Contoh: 42,5'),
      validator: (v) => detikDariMenit(v ?? '') == null ? 'Isi 1 sampai 240 menit, misalnya 42,5.' : null,
    );
    final target = TextFormField(
      controller: _target,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'Target jumlah soal'),
      validator: (v) => _jumlah(v ?? '') == null ? 'Isi angka 0 sampai 200.' : null,
    );
    return AlertDialog(
      scrollable: true,
      title: Text(widget.subtes == null ? 'Tambah subtes' : 'Ubah subtes'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nama,
                decoration: const InputDecoration(labelText: 'Nama subtes'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Wajib diisi.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _singkatan,
                decoration: const InputDecoration(labelText: 'Singkatan (opsional)', hintText: 'Contoh: PU'),
              ),
              const SizedBox(height: 12),
              // Bersebelahan di layar sempit atau dengan teks besar, nama kedua kolomnya terpotong.
              if (MediaQuery.sizeOf(context).width < 380 * MediaQuery.textScalerOf(context).scale(1)) ...[
                durasi,
                const SizedBox(height: 12),
                target,
              ] else
                Row(
                  // Galat di bawah salah satu kolom tidak menggeser kolom yang lain.
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: durasi),
                    const SizedBox(width: 12),
                    Expanded(child: target),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            final lama = widget.subtes;
            Navigator.pop(
              context,
              Subtes(
                id: lama?.id ?? idAcak('s'),
                nama: _nama.text.trim(),
                singkatan: _singkatan.text.trim(),
                durasiDetik: detikDariMenit(_durasi.text)!,
                targetSoal: _jumlah(_target.text)!,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
