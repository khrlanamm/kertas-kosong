import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/model.dart';
import '../../../tema.dart';
import '../../../util/admin/data_pengguna.dart';
import '../../../util/profil.dart' show labelJenisKelamin, labelJenjang;

/// Baris filter menu Pengguna: satu chip per filter, masing-masing membuka menu pilihan berhitungan. Chip aktif
/// menampilkan pilihannya ("Program: Bimbel Ayo Kuliah 2027") dan tombol hapus. Jenis program dipilih lewat chip Program
/// ("Semua bimbel", "Semua seminar", atau satu program), jadi program dan jenisnya tidak bisa bertentangan. Chip Peran di
/// program tidak tampil untuk lingkup seminar, dan chip Status pendaftaran tidak tampil untuk "Belum mendaftar program".
///
/// Di ponsel chipnya dilipat di balik tombol "Filter", karena ketujuhnya memakan lima baris di atas kartu pertama. Chip yang
/// sedang aktif tetap tampil dan bisa diganti atau dihapus.
class BarisFilterPengguna extends StatelessWidget {
  const BarisFilterPengguna({
    super.key,
    required this.filter,
    required this.semua,
    required this.program,
    required this.padaUbah,
    required this.buka,
    required this.padaBuka,
    this.pendaftaranSiap = true,
    this.programSiap = true,
  });

  final FilterPengguna filter;

  /// Semua akun beserta pendaftarannya, sebelum difilter. Angka tiap pilihan dihitung dari sini.
  final List<BarisPengguna> semua;

  /// Program untuk menu Program, menurut urutan tampil.
  final List<ProgramBimbel> program;
  final ValueChanged<FilterPengguna> padaUbah;

  /// Semua chip sedang dibuka di ponsel. Disimpan halamannya: baris ini dibuang selagi daftarnya digulir jauh ke bawah.
  final bool buka;
  final ValueChanged<bool> padaBuka;

  /// Pendaftaran program sudah dimuat. Selama belum, chip yang bergantung pada pendaftaran dinonaktifkan.
  final bool pendaftaranSiap;

  /// [program] sudah dimuat. Selama belum, judul program yang dipilih belum diketahui.
  final bool programSiap;

  @override
  Widget build(BuildContext context) {
    final f = filter;
    final lipat = MediaQuery.sizeOf(context).width < 600;
    // Kata cari diterapkan sekali; angka tiap pilihan = filter yang diganti satu pilihannya, pada daftar ini.
    final dasar = FilterPengguna(cari: f.cari).terapkan(semua);
    int n(FilterPengguna g) => g.tanpaCari.hitung(dasar);

    final bimbel = [for (final p in program) if (p.jenis == JenisProgram.bimbel) p];
    final seminar = [for (final p in program) if (p.jenis == JenisProgram.seminar) p];
    final programTerpilih = f.programId == null ? null : program.where((p) => p.id == f.programId).firstOrNull;

    String? labelProgram() {
      if (f.belumMendaftar) return 'Belum mendaftar program';
      if (programTerpilih != null) return 'Program: ${judulDenganStatus(programTerpilih)}';
      if (f.programId != null) return programSiap ? 'Program: (program tidak ditemukan)' : 'Program: belum dimuat';
      return switch (f.jenis) {
        JenisProgram.bimbel => 'Program: Semua bimbel',
        JenisProgram.seminar => 'Program: Semua seminar',
        null => null,
      };
    }

    final chip = [
      _ChipFilter(
        kunci: 'peran-akun',
        label: 'Peran akun',
        aktif: f.peranAkun == null ? null : 'Peran akun: ${f.peranAkun == Peran.admin ? 'Admin' : 'Siswa'}',
        padaHapus: () => padaUbah(f.denganPeranAkun(null)),
        menu: [
          _ItemFilter('filter-peran-akun-semua', 'Semua peran', n(f.denganPeranAkun(null)), f.peranAkun == null, () => padaUbah(f.denganPeranAkun(null))),
          for (final (r, l) in const [(Peran.siswa, 'Siswa'), (Peran.admin, 'Admin')])
            _ItemFilter('filter-peran-akun-${r.name}', l, n(f.denganPeranAkun(r)), f.peranAkun == r, () => padaUbah(f.denganPeranAkun(r))),
        ],
      ),
      _ChipFilter(
        kunci: 'program',
        label: 'Program',
        aktif: labelProgram(),
        lebarMaks: 320,
        nonaktif: !pendaftaranSiap,
        padaHapus: () => padaUbah(f.denganJenis(null)),
        menu: [
          _ItemFilter(
            'filter-program-semua',
            'Semua program',
            n(f.denganJenis(null)),
            !f.belumMendaftar && f.jenis == null,
            () => padaUbah(f.denganJenis(null)),
          ),
          _ItemFilter('filter-program-belum', 'Belum mendaftar program', n(f.denganBelumMendaftar()), f.belumMendaftar, () => padaUbah(f.denganBelumMendaftar())),
          for (final (jenis, daftar, semuaLabel) in [
            (JenisProgram.bimbel, bimbel, 'Semua bimbel'),
            (JenisProgram.seminar, seminar, 'Semua seminar'),
          ]) ...[
            _JudulMenu(jenis.label),
            _ItemFilter(
              'filter-program-${jenis.name}',
              semuaLabel,
              n(f.denganJenis(jenis)),
              f.programId == null && f.jenis == jenis,
              () => padaUbah(f.denganJenis(jenis)),
            ),
            for (final p in daftar)
              _ItemFilter(
                'filter-program-${p.id}',
                judulDenganStatus(p),
                n(f.denganProgram(p)),
                f.programId == p.id,
                () => padaUbah(f.denganProgram(p)),
                menjorok: true,
              ),
          ],
        ],
      ),
      if (f.peranTersedia)
        _ChipFilter(
          kunci: 'peran-program',
          label: 'Peran di program',
          aktif: f.peran == null ? null : 'Peran: ${f.peran!.label}',
          nonaktif: !pendaftaranSiap,
          padaHapus: () => padaUbah(f.denganPeran(null)),
          menu: [
            _ItemFilter('filter-peran-program-semua', 'Semua peran', n(f.denganPeran(null)), f.peran == null, () => padaUbah(f.denganPeran(null))),
            for (final r in PeranProgram.values)
              _ItemFilter('filter-peran-program-${r.name}', r.label, n(f.denganPeran(r)), f.peran == r, () => padaUbah(f.denganPeran(r))),
            if (f.jenis == null) const _CatatanMenu('Memilih peran menampilkan program bimbel saja.'),
          ],
        ),
      if (f.statusTersedia)
        _ChipFilter(
          kunci: 'status-pendaftaran',
          label: 'Status pendaftaran',
          aktif: f.status == null ? null : 'Status: ${f.status!.label}',
          nonaktif: !pendaftaranSiap,
          padaHapus: () => padaUbah(f.denganStatus(null)),
          menu: [
            _ItemFilter('filter-status-pendaftaran-semua', 'Semua status', n(f.denganStatus(null)), f.status == null, () => padaUbah(f.denganStatus(null))),
            for (final st in StatusPendaftar.values)
              _ItemFilter('filter-status-pendaftaran-${st.name}', st.label, n(f.denganStatus(st)), f.status == st, () => padaUbah(f.denganStatus(st))),
          ],
        ),
      _ChipFilter(
        kunci: 'jenjang',
        label: 'Status pendidikan',
        aktif: switch (f.jenjang) {
          null => null,
          '' => 'Pendidikan: belum diisi',
          final j => 'Pendidikan: ${labelJenjang[j] ?? j}',
        },
        padaHapus: () => padaUbah(f.denganJenjang(null)),
        menu: [
          _ItemFilter('filter-jenjang-semua', 'Semua', n(f.denganJenjang(null)), f.jenjang == null, () => padaUbah(f.denganJenjang(null))),
          for (final j in Kontrak.daftarJenjang)
            _ItemFilter('filter-jenjang-$j', labelJenjang[j] ?? j, n(f.denganJenjang(j)), f.jenjang == j, () => padaUbah(f.denganJenjang(j))),
          _ItemFilter('filter-jenjang-kosong', 'Belum diisi', n(f.denganJenjang('')), f.jenjang == '', () => padaUbah(f.denganJenjang(''))),
        ],
      ),
      _ChipFilter(
        kunci: 'jenis-kelamin',
        label: 'Jenis kelamin',
        aktif: f.jenisKelamin == '' ? 'Jenis kelamin: belum diisi' : labelJenisKelamin[f.jenisKelamin] ?? f.jenisKelamin,
        padaHapus: () => padaUbah(f.denganJenisKelamin(null)),
        menu: [
          _ItemFilter('filter-jenis-kelamin-semua', 'Semua', n(f.denganJenisKelamin(null)), f.jenisKelamin == null, () => padaUbah(f.denganJenisKelamin(null))),
          for (final j in Kontrak.daftarJenisKelamin)
            _ItemFilter('filter-jenis-kelamin-$j', labelJenisKelamin[j] ?? j, n(f.denganJenisKelamin(j)), f.jenisKelamin == j, () => padaUbah(f.denganJenisKelamin(j))),
          _ItemFilter('filter-jenis-kelamin-kosong', 'Belum diisi', n(f.denganJenisKelamin('')), f.jenisKelamin == '', () => padaUbah(f.denganJenisKelamin(''))),
        ],
      ),
      _ChipFilter(
        kunci: 'foto',
        label: 'Foto profil',
        aktif: switch (f.adaFoto) {
          true => 'Foto profil: ada',
          false => 'Foto profil: belum ada',
          null => null,
        },
        padaHapus: () => padaUbah(f.denganAdaFoto(null)),
        menu: [
          _ItemFilter('filter-foto-semua', 'Semua', n(f.denganAdaFoto(null)), f.adaFoto == null, () => padaUbah(f.denganAdaFoto(null))),
          _ItemFilter('filter-foto-ada', 'Sudah ada', n(f.denganAdaFoto(true)), f.adaFoto == true, () => padaUbah(f.denganAdaFoto(true))),
          _ItemFilter('filter-foto-belum', 'Belum ada', n(f.denganAdaFoto(false)), f.adaFoto == false, () => padaUbah(f.denganAdaFoto(false))),
        ],
      ),
    ];
    return Wrap(
      key: const ValueKey('filter-pengguna'),
      spacing: Jarak.s2,
      // Sasaran sentuh chip sudah memberi 8 dp di atas dan bawahnya.
      runSpacing: 0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (lipat)
          OutlinedButton.icon(
            key: const ValueKey('filter-buka'),
            onPressed: () => padaBuka(!buka),
            icon: Icon(buka ? Icons.expand_less : Icons.filter_list),
            label: Text(buka ? 'Tutup filter' : 'Filter'),
          ),
        for (final c in chip)
          if (!lipat || buka || c.aktif != null) c,
        if (f.jumlahAktif > 0)
          TextButton.icon(
            key: const ValueKey('filter-hapus-semua'),
            onPressed: () => padaUbah(f.kosong),
            icon: const Icon(Icons.filter_alt_off_outlined),
            label: const Text('Hapus semua filter'),
          ),
      ],
    );
  }
}

/// Satu chip filter yang membuka menu. [aktif] = label saat ada pilihan (null: tidak aktif, chip memakai [label]).
class _ChipFilter extends StatefulWidget {
  _ChipFilter({
    required this.kunci,
    required this.label,
    required this.aktif,
    required this.menu,
    required this.padaHapus,
    this.lebarMaks = 260,
    this.nonaktif = false,
  }) : super(key: ValueKey('chip-$kunci'));

  final String kunci;
  final String label;
  final String? aktif;
  final List<Widget> menu;
  final VoidCallback padaHapus;
  final double lebarMaks;
  final bool nonaktif;

  @override
  State<_ChipFilter> createState() => _ChipFilterState();
}

class _ChipFilterState extends State<_ChipFilter> {
  /// Dipindahkan ke chip setiap kali menunya dibuka, juga dengan mouse, lalu ke pilihan yang sedang berlaku (lihat [_ItemFilter]):
  /// Escape menutup menu dan panah berpindah pilihan. Sesudah menunya tertutup fokusnya kembali ke chip.
  final FocusNode _fokus = FocusNode();

  @override
  void dispose() {
    _fokus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _ChipFilter(:kunci, :label, :aktif, :menu, :padaHapus, :lebarMaks, :nonaktif) = widget;
    return MenuAnchor(
      childFocusNode: _fokus,
      // Sama dengan popupMenuTheme portal: putih, garis tipis, sudut sedang.
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Colors.white),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(3),
        side: WidgetStatePropertyAll(BorderSide(color: Warna.garis)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: Sudut.rSedang)),
      ),
      menuChildren: menu,
      builder: (context, kendali, _) => FilterChip(
        key: ValueKey('filter-$kunci'),
        focusNode: _fokus,
        selected: aktif != null,
        showCheckmark: false,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        label: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: lebarMaks),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(aktif ?? label, overflow: TextOverflow.ellipsis)),
              if (aktif == null) const Icon(Icons.arrow_drop_down, size: 20),
            ],
          ),
        ),
        tooltip: aktif == null ? 'Pilih $label' : null,
        onSelected: nonaktif ? null : (_) => kendali.isOpen ? kendali.close() : kendali.open(),
        onDeleted: aktif == null || nonaktif ? null : padaHapus,
        deleteButtonTooltipMessage: 'Hapus filter $label',
      ),
    );
  }
}

/// Satu pilihan di menu filter: tanda centang bila terpilih, label, dan jumlah akun yang cocok.
class _ItemFilter extends StatelessWidget {
  const _ItemFilter(this.kunci, this.label, this.jumlah, this.terpilih, this.padaPilih, {this.menjorok = false});

  final String kunci;
  final String label;
  final int jumlah;
  final bool terpilih;
  final VoidCallback padaPilih;
  final bool menjorok;

  @override
  Widget build(BuildContext context) => MenuItemButton(
    key: ValueKey(kunci),
    // Tanpa ini panah bawah dari chip bisa masuk ke tombol halaman yang tertutup menu, bukan ke pilihannya.
    autofocus: terpilih,
    onPressed: padaPilih,
    leadingIcon: SizedBox(width: menjorok ? 40 : 24, child: Align(alignment: Alignment.centerRight, child: Icon(terpilih ? Icons.check : null, size: 20))),
    trailingIcon: Padding(
      padding: const EdgeInsetsDirectional.only(start: Jarak.s4),
      child: Text('$jumlah', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup)),
    ),
    child: ConstrainedBox(
      // Ikon centang, jumlah, dan bantalan menu memakan sekitar 160; sisanya untuk label supaya jumlah tetap terlihat di ponsel.
      constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width - 160).clamp(120, 320)),
      // Dua baris: judul program berakhiran status ("(draf)"), dan di ponsel ujung itu yang terpotong bila hanya satu baris.
      child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: terpilih ? const TextStyle(fontWeight: FontWeight.w600) : null),
    ),
  );
}

/// Judul kelompok di menu Program ("Bimbel", "Seminar").
class _JudulMenu extends StatelessWidget {
  const _JudulMenu(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s3, Jarak.s1),
    child: Text(teks, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Warna.teksRedup)),
  );
}

/// Catatan kecil di bawah pilihan menu.
class _CatatanMenu extends StatelessWidget {
  const _CatatanMenu(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s2, Jarak.s3, Jarak.s2),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: Text(teks, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup)),
    ),
  );
}
