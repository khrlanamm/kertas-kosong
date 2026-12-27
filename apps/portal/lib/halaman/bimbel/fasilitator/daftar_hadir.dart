import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../../layanan/bimbel/fungsi_bimbel.dart' show BonusPeserta;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/peringkat.dart' show labelNama;
import '../../../util/saring.dart';
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show JudulBagian;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show pantauNama, skorSemuaProvider;
import '../../../widget/saringan.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../admin/pendaftar/providers_pendaftar.dart' show satuPendaftarProvider;
import 'dialog_tambah_hadir.dart';
import 'penyedia_fasilitator.dart';

/// Bonus [nama] yang bukan bilangan bulat 0..[maks] ditolak di sini, sebelum ada yang dikirim. Server menolaknya dengan pesan yang
/// sama tanpa nama (kontrak 8.6).
String pesanBonusSalah(String nama, int maks) => 'Bonus $nama harus bilangan bulat 0 sampai $maks. Belum ada bonus yang disimpan.';

/// Mengapa fasilitator belum atau tidak lagi bisa mengubah kehadiran [p] (hadir manual, bonus, hapus hadir; jendela kontrak, juga
/// ditegakkan server); null bila bisa. Admin tidak dibatasi.
String? alasanKehadiranTertahan(ProgramBimbel program, Pertemuan p, DateTime sekarang, {required bool admin}) {
  final mulai = p.mulai;
  if (admin || mulai == null || p.selesai == null || p.dalamJendelaManual(sekarang, program.poin.abstrakHari)) return null;
  return sekarang.isBefore(mulai)
      ? 'Hadir manual, bonus, dan hapus hadir bisa dipakai mulai ${formatTanggalSingkat(mulai)}.'
      : 'Batas waktu mengubah kehadiran pertemuan ini sudah lewat. Hubungi panitia bila masih ada yang perlu diperbaiki.';
}

/// Bonus dari [teks] bila bilangan bulat 0..[maks], selain itu null.
int? uraiBonus(String teks, int maks) {
  final n = int.tryParse(teks.trim());
  return n != null && n >= 0 && n <= maks ? n : null;
}

/// Keadaan bonus yang belum disimpan, dibagikan [DaftarHadir] ke halaman induknya supaya tombol Simpan bonus bisa menempel di
/// bilah bawah halaman dan halaman bisa bertanya sebelum ditinggalkan. Ketikannya juga dipegang di sini, jadi tidak hilang selama
/// Mode layar bersama menyembunyikan daftar hadirnya.
class PengendaliBonus extends ChangeNotifier {
  /// Isi kolom bonus yang sedang diketik, per uid.
  final Map<String, String> _teks = {};
  int _berubah = 0;
  bool _sibuk = false;
  VoidCallback? _simpan;

  /// Jumlah baris yang bonusnya berbeda dari nilai tersimpan.
  int get berubah => _berubah;

  /// Bonus sedang dikirim, atau catatan hadir sedang dihapus.
  bool get sibuk => _sibuk;

  /// Simpan semua bonus yang berubah; null bila tidak ada yang bisa disimpan. Yang dijalankan selalu milik daftar hadir yang
  /// sedang tampil: daftarnya dibangun ulang sesudah Mode layar bersama ditutup.
  VoidCallback? get simpan => _simpan == null ? null : () => _simpan?.call();

  void _atur({required int berubah, required bool sibuk, required VoidCallback? simpan}) {
    final ganti = berubah != _berubah || sibuk != _sibuk || (simpan == null) != (_simpan == null);
    _berubah = berubah;
    _sibuk = sibuk;
    _simpan = simpan;
    if (ganti) notifyListeners();
  }
}

/// Daftar hadir langsung satu pertemuan: nama, kelas asal, penanda lintas kelas dan manual, waktu, poin dasar, editor bonus
/// per baris, pencarian nama, tambah hadir manual, dan hapus hadir. Hanya untuk fasilitator slot dan admin; jangan dibagikan
/// lewat Meet. Dengan [pengendali], tombol Simpan bonus tidak tampil di sini tetapi di bilah bawah halaman induk.
class DaftarHadir extends ConsumerStatefulWidget {
  const DaftarHadir({super.key, required this.program, required this.pertemuan, required this.admin, this.bacaSaja = false, this.tertahan, this.pengendali});

  final ProgramBimbel program;
  final Pertemuan pertemuan;

  /// Yang membuka admin: orang yang bukan peserta lagi tampil dengan namanya, seperti di CSV kehadiran.
  final bool admin;

  /// Program selesai: hanya tampil, tanpa aksi.
  final bool bacaSaja;

  /// Mengapa kehadiran sedang tidak bisa diubah ([alasanKehadiranTertahan]): tombol dan kolomnya mati, dan kalimat ini tampil di
  /// bawah tombolnya. Null bila bisa.
  final String? tertahan;

  final PengendaliBonus? pengendali;

  @override
  ConsumerState<DaftarHadir> createState() => _DaftarHadirState();
}

class _DaftarHadirState extends ConsumerState<DaftarHadir> {
  /// Isi kolom bonus yang sedang diketik, per uid.
  late final Map<String, String> _teksBonus = widget.pengendali?._teks ?? {};
  bool _menyimpan = false;
  String? _uidDihapus;

  /// Simpan bonus baru saja ditolak karena isian yang salah; null lagi begitu ada bonus yang diubah.
  String? _galatBonus;

  /// Baris yang sedang tampil, per uid.
  final Map<String, GlobalKey<_BarisHadirState>> _kunciBaris = {};

  /// Uid yang kolom bonusnya sedang berfokus.
  final Set<String> _fokusBonus = {};

  /// Urutan uid yang sedang tampil, diperbarui tiap bangunan. Selama ada bonus yang sedang diisi, urutan ini ditahan.
  List<String> _urutanTampil = const [];

  /// Uid hadir baru yang ditaruh di bawah selama urutan ditahan.
  final Set<String> _uidTertahan = {};

  final TextEditingController _cari = TextEditingController();

  @override
  void dispose() {
    widget.pengendali?._simpan = null;
    _cari.dispose();
    super.dispose();
  }

  KunciPertemuan get _kunci => (programId: widget.program.id, pertemuanId: widget.pertemuan.id);
  int get _bonusMaks => widget.program.poin.bonusMaks;

  /// Baris yang bonusnya sudah diubah dari nilai tersimpan.
  List<Absen> _berubah(List<Absen> daftar) => [
    for (final a in daftar)
      if (_teksBonus[a.uid] case final teks? when teks.trim() != '${a.poinBonus}' && uraiBonus(teks, _bonusMaks) != a.poinBonus) a,
  ];

  void _padaFokusBonus(String uid, bool fokus) {
    // Tanpa setState: daftar tidak boleh bergeser tepat saat fokus berpindah (mis. ke tombol Hapus hadir). Urutan terbaru
    // dipakai lagi pada bangunan berikutnya.
    if (fokus) {
      _fokusBonus.add(uid);
    } else {
      _fokusBonus.remove(uid);
    }
  }

  /// Urutan tampil: terbaru di atas. Selama ada bonus yang sedang diisi (berfokus atau belum disimpan), baris yang sudah
  /// tampil tetap di tempatnya dan yang baru hadir ditaruh di bawah. Tanpa ini tiap peserta yang memindai menyisip di indeks
  /// 0, mendorong kolom yang sedang diketik keluar dari jangkauan dan menggeser tombol Hapus hadir di bawah jari.
  List<Absen> _urutkan(List<Absen> daftar) {
    final terbaruDulu = [...daftar]..sort((a, b) {
      final c = (b.waktu?.millisecondsSinceEpoch ?? 0).compareTo(a.waktu?.millisecondsSinceEpoch ?? 0);
      return c != 0 ? c : a.uid.compareTo(b.uid);
    });
    final mengedit = _fokusBonus.isNotEmpty || _berubah(daftar).isNotEmpty;
    // Belum ada urutan yang perlu ditahan: daftar baru dibuka, juga saat kembali dari Mode layar bersama dengan bonus terisi.
    if (!mengedit || _urutanTampil.isEmpty) {
      _urutanTampil = [for (final a in terbaruDulu) a.uid];
      _uidTertahan.clear();
      return terbaruDulu;
    }
    final menurutUid = {for (final a in daftar) a.uid: a};
    final lama = [for (final uid in _urutanTampil) ?menurutUid[uid]];
    final sudahAda = {for (final a in lama) a.uid};
    final baru = [for (final a in terbaruDulu) if (!sudahAda.contains(a.uid)) a];
    final hasil = [...lama, ...baru];
    _urutanTampil = [for (final a in hasil) a.uid];
    // Ditambah, bukan diganti: pendatang dari bangunan sebelumnya masih di bawah. Yang hadirnya sudah dihapus tidak dihitung lagi.
    _uidTertahan
      ..addAll([for (final a in baru) a.uid])
      ..retainAll(menurutUid.keys);
    return hasil;
  }

  Future<void> _simpanBonus(List<Absen> daftar, Map<String, String> nama) async {
    final ubahan = _berubah(daftar);
    final kirim = <BonusPeserta>[];
    for (final a in ubahan) {
      final n = uraiBonus(_teksBonus[a.uid]!, _bonusMaks);
      if (n == null) {
        // Tanpa SnackBar: ia menutupi kolom terbawah, yaitu kolom yang harus dibetulkan. Barisnya sendiri yang ditunjukkan, karena
        // tombol Simpan ada di bilah bawah dan barisnya bisa jauh di luar layar atau tersembunyi oleh pencarian.
        setState(() {
          if (_kunciBaris[a.uid]?.currentState == null) _cari.clear();
          _galatBonus = pesanBonusSalah(labelNama(nama[a.uid] ?? ''), _bonusMaks);
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _kunciBaris[a.uid]?.currentState?.tunjukkan());
        return;
      }
      kirim.add(BonusPeserta(uid: a.uid, bonus: n));
    }
    if (kirim.isEmpty) return;
    setState(() {
      _menyimpan = true;
      _galatBonus = null;
    });
    final fungsi = ref.read(fungsiBimbelProvider);
    var tersimpan = 0;
    try {
      // Sebanyak satu transaksi server: tiap panggilan tersimpan seluruhnya atau tidak sama sekali, jadi [tersimpan] selalu tepat.
      for (var i = 0; i < kirim.length; i += Kontrak.batasBonusPotonganTransaksi) {
        final potong = kirim.sublist(i, (i + Kontrak.batasBonusPotonganTransaksi).clamp(0, kirim.length));
        await fungsi.beriBonus(widget.program.id, widget.pertemuan.id, potong);
        tersimpan += potong.length;
        // Sudah tersimpan: selanjutnya ikuti nilai server. Bila ketikannya tetap dipegang, perubahan dari perangkat lain
        // dianggap "belum disimpan" di sini dan tertimpa pada penyimpanan berikutnya.
        for (final b in potong) {
          _teksBonus.remove(b.uid);
        }
      }
      if (!mounted) return;
      tampilkanPesan(context, 'Bonus disimpan untuk $tersimpan peserta.');
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      // Mungkin ada yang baru saja bukan peserta lagi, atau kelasnya baru dikosongkan: dengan skor yang terbaru barisnya bertanda dan
      // tidak ikut dikirim lagi.
      ref.invalidate(skorSemuaProvider(widget.program.id));
      tampilkanPesan(context, tersimpan == 0 ? e.pesan : 'Bonus $tersimpan peserta tersimpan. Sisanya belum: ${e.pesan}', galat: true);
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _hapus(Absen a, String nama) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus catatan hadir?',
      isi: '$nama akan dicatat tidak hadir di pertemuan ini. Poin dasar dan bonusnya dari pertemuan ini ikut dikurangkan.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() => _uidDihapus = a.uid);
    try {
      final ada = await ref.read(fungsiBimbelProvider).hapusHadir(widget.program.id, widget.pertemuan.id, a.uid);
      if (!mounted) return;
      _teksBonus.remove(a.uid);
      tampilkanPesan(context, ada ? 'Catatan hadir $nama dihapus.' : 'Catatan hadir $nama sudah tidak ada.');
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      tampilkanPesan(context, e.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _uidDihapus = null);
    }
  }

  Future<void> _tambah() async {
    await showDialog<void>(
      context: context,
      builder: (_) => DialogTambahHadir(programId: widget.program.id, pertemuanId: widget.pertemuan.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final absen = ref.watch(absenPertemuanProvider(_kunci));
    final skor = ref.watch(skorSemuaProvider(widget.program.id));
    return absen.when(
      loading: () => const Padding(padding: EdgeInsets.all(Jarak.s6), child: Memuat(pesan: 'Memuat daftar hadir...')),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(absenPertemuanProvider(_kunci))),
      data: (daftar) {
        final peserta = pantauNama(ref, widget.program.id, skor, [for (final a in daftar) a.uid], bedakan: !widget.bacaSaja);
        final tanpaBonus = {
          for (final a in daftar)
            if (a.uji)
              a.uid: _TanpaBonus.percobaan
            else if (peserta.tanpaSkor.contains(a.uid))
              a.uid: _TanpaBonus.bukanPeserta
            else if (peserta.tanpaKelas.contains(a.uid))
              a.uid: _TanpaBonus.belumBerkelas,
        };
        // Tanpa kolom Bonus, ketikan lamanya tidak ikut disimpan dan tidak menahan tombol Simpan bonus.
        _teksBonus.removeWhere((uid, _) => tanpaBonus.containsKey(uid));
        // Skor orang yang bukan peserta lagi sudah dihapus, jadi namanya dari pendaftarannya. Hanya admin yang boleh membacanya.
        final nama = {
          ...peserta.nama,
          if (widget.admin)
            for (final MapEntry(key: uid, value: sebab) in tanpaBonus.entries)
              if (sebab == _TanpaBonus.bukanPeserta)
                uid: ?ref.watch(satuPendaftarProvider((programId: widget.program.id, uid: uid))).value?.nama,
        };
        return _isi(context, _urutkan(daftar), nama, tanpaBonus);
      },
    );
  }

  Widget _isi(BuildContext context, List<Absen> daftar, Map<String, String> nama, Map<String, _TanpaBonus> tanpaBonus) {
    final tema = Theme.of(context);
    final lintas = daftar.where((a) => a.lintasKelas).length;
    final berubah = _berubah(daftar);
    final sibuk = _menyimpan || _uidDihapus != null;
    final tertahan = widget.tertahan;
    final simpan = widget.bacaSaja || tertahan != null || sibuk || berubah.isEmpty ? null : () => _simpanBonus(daftar, nama);
    final pengendali = widget.pengendali;
    if (pengendali != null) {
      // Setelah bingkai: halaman induk membangun ulang bilah bawahnya, dan itu tidak boleh terjadi di tengah build ini.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) pengendali._atur(berubah: widget.bacaSaja ? 0 : berubah.length, sibuk: sibuk, simpan: simpan);
      });
    }
    // Pencarian hanya menyaring tampilan; bonus baris yang tersembunyi tetap ikut disimpan.
    final kueri = _cari.text;
    final tampil = [
      for (final a in daftar)
        if (cocokCari([nama[a.uid], labelNama(nama[a.uid] ?? '')], kueri)) a,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JudulBagian('Daftar hadir', ikon: Icons.how_to_reg_outlined),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 32 + Jarak.s3),
          child: Semantics(
            liveRegion: true,
            child: Text('${daftar.length} hadir, $lintas dari kelas lain', style: tema.textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
          ),
        ),
        const SizedBox(height: Jarak.s4),
        if (!widget.bacaSaja)
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              OutlinedButton.icon(
                onPressed: sibuk || tertahan != null ? null : _tambah,
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Tambah hadir manual'),
              ),
              if (pengendali == null) TombolSimpanBonus(berubah: berubah.length, menyimpan: _menyimpan, simpan: simpan),
            ],
          ),
        if (!widget.bacaSaja) ...[
          const SizedBox(height: Jarak.s2),
          Text(tertahan ?? 'Bonus per peserta: 0 sampai $_bonusMaks poin.', style: tema.textTheme.bodySmall),
        ],
        if (_galatBonus != null) ...[
          const SizedBox(height: Jarak.s2),
          Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galatBonus!),
        ],
        const SizedBox(height: Jarak.s3),
        if (daftar.length > 1) ...[
          KolomCari(controller: _cari, label: 'Cari nama peserta', padaUbah: () => setState(() {})),
          const SizedBox(height: Jarak.s3),
        ],
        if (daftar.isEmpty)
          const Kosong(ikon: Icons.how_to_reg_outlined, judul: 'Belum ada yang hadir', pesan: 'Peserta yang absen akan muncul di sini secara langsung.')
        else if (tampil.isEmpty)
          KosongSaring(
            pesan: 'Tidak ada peserta hadir dengan nama itu.',
            padaReset: () => setState(_cari.clear),
          )
        else
          for (final a in tampil)
            Padding(
              key: ValueKey(a.uid),
              padding: const EdgeInsets.only(bottom: Jarak.s2),
              child: _BarisHadir(
                key: _kunciBaris[a.uid] ??= GlobalKey(),
                absen: a,
                nama: labelNama(nama[a.uid] ?? ''),
                mulai: widget.pertemuan.mulai,
                tanpaBonus: tanpaBonus[a.uid],
                bonusMaks: _bonusMaks,
                teksAwal: _teksBonus[a.uid],
                bacaSaja: widget.bacaSaja,
                sibuk: sibuk || tertahan != null,
                ditolak: _galatBonus != null,
                menghapus: _uidDihapus == a.uid,
                padaUbah: (teks) => setState(() {
                  _teksBonus[a.uid] = teks;
                  _galatBonus = null;
                }),
                padaFokus: (fokus) => _padaFokusBonus(a.uid, fokus),
                padaHapus: () => _hapus(a, labelNama(nama[a.uid] ?? '')),
              ),
            ),
        // Di bawah daftar, bukan di atasnya: catatan ini tidak boleh menggeser baris yang sedang diisi.
        if (_uidTertahan.isNotEmpty)
          Text('${_uidTertahan.length} hadir baru ada di baris paling bawah. Urutan ditahan sampai bonus selesai diisi.', style: tema.textTheme.bodySmall),
      ],
    );
  }
}

/// Tombol Simpan bonus beserta jumlah baris yang berubah. Dipakai di daftar hadir dan di bilah bawah halaman QR.
class TombolSimpanBonus extends StatelessWidget {
  const TombolSimpanBonus({super.key, required this.berubah, required this.menyimpan, required this.simpan});

  final int berubah;
  final bool menyimpan;
  final VoidCallback? simpan;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: simpan,
    icon: menyimpan ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
    label: Text(berubah == 0 ? 'Simpan bonus' : 'Simpan bonus ($berubah)'),
  );
}

/// Mengapa satu baris tidak punya kolom Bonus: server menolak bonusnya, dan satu yang ditolak menggagalkan semua yang dikirim bersamanya.
enum _TanpaBonus {
  /// Admin yang mencoba absen di program uji.
  percobaan('Absen percobaan', 'Absen percobaan admin tidak bisa diberi bonus.'),

  /// Pendaftarannya tidak lagi diterima.
  bukanPeserta('Bukan peserta lagi', 'Pendaftarannya tidak lagi diterima, jadi bonusnya tidak bisa diubah.'),

  /// Kelasnya dikosongkan sesudah ia hadir; kolomnya kembali begitu ia dibagi ke kelas lagi.
  belumBerkelas(null, 'Belum dibagi ke kelas, jadi bonusnya belum bisa diubah.');

  const _TanpaBonus(this.label, this.keterangan);

  final String? label;
  final String keterangan;
}

class _BarisHadir extends StatefulWidget {
  const _BarisHadir({
    super.key,
    required this.absen,
    required this.nama,
    required this.mulai,
    required this.tanpaBonus,
    required this.bonusMaks,
    required this.teksAwal,
    required this.bacaSaja,
    required this.sibuk,
    required this.ditolak,
    required this.menghapus,
    required this.padaUbah,
    required this.padaFokus,
    required this.padaHapus,
  });

  final Absen absen;
  final String nama;

  /// Jam mulai pertemuannya: hadir yang dicatat di hari lain ditulis beserta tanggalnya.
  final DateTime? mulai;

  /// Mengapa baris ini tidak punya kolom Bonus; null bila punya.
  final _TanpaBonus? tanpaBonus;
  final int bonusMaks;
  final String? teksAwal;
  final bool bacaSaja;
  final bool sibuk;

  /// Simpan bonus ditolak: kolom yang salah menulis batasnya. Sebelum itu cukup bingkai merah, supaya baris tidak bergeser selagi
  /// mengetik.
  final bool ditolak;
  final bool menghapus;
  final ValueChanged<String> padaUbah;

  /// Kolom bonus baris ini mendapat atau kehilangan fokus.
  final ValueChanged<bool> padaFokus;
  final VoidCallback padaHapus;

  @override
  State<_BarisHadir> createState() => _BarisHadirState();
}

class _BarisHadirState extends State<_BarisHadir> {
  late final TextEditingController _pengendali = TextEditingController(text: widget.teksAwal ?? '${widget.absen.poinBonus}');
  final FocusNode _fokus = FocusNode();

  @override
  void initState() {
    super.initState();
    _fokus.addListener(_saatFokusBerubah);
  }

  void _saatFokusBerubah() => widget.padaFokus(_fokus.hasFocus);

  /// Gulir ke baris ini dan fokuskan kolom bonusnya.
  Future<void> tunjukkan() => tunjukkanDiLayar(context, posisi: 0.3, fokus: _fokus);

  @override
  void didUpdateWidget(_BarisHadir lama) {
    super.didUpdateWidget(lama);
    // Bonus tersimpan berubah dari server (mis. setelah disimpan) dan pengguna tidak sedang mengubahnya, atau ketikannya dibuang
    // karena orangnya tidak bisa diberi bonus lagi: ikuti server.
    if (widget.tanpaBonus != null || (lama.absen.poinBonus != widget.absen.poinBonus && _pengendali.text.trim() == '${lama.absen.poinBonus}')) {
      _pengendali.text = '${widget.absen.poinBonus}';
    }
  }

  @override
  void dispose() {
    final berfokus = _fokus.hasFocus;
    _fokus
      ..removeListener(_saatFokusBerubah)
      ..dispose();
    // Baris hilang saat berfokus: induk tidak boleh menahan urutan karena kolom yang sudah tidak ada.
    if (berfokus) widget.padaFokus(false);
    _pengendali.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final a = widget.absen;
    final tanpaBonus = widget.tanpaBonus;
    // Bonus tersimpan yang melebihi batas (batasnya diturunkan sesudah bonus diberi) bukan kesalahan yang perlu dibetulkan: baris yang
    // tidak diubah tidak ikut dikirim.
    final salah = _pengendali.text.trim() != '${a.poinBonus}' && uraiBonus(_pengendali.text, widget.bonusMaks) == null;
    // Keterangan sekunder dalam satu baris redup; hanya penanda khusus (lintas kelas, manual) yang berupa label.
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.nama, style: tema.textTheme.titleSmall),
        const SizedBox(height: Jarak.s1),
        Wrap(
          spacing: Jarak.s3,
          runSpacing: Jarak.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Keterangan(ikon: Icons.groups_outlined, teks: a.kelasAsal.isEmpty ? 'Kelas -' : 'Kelas ${a.kelasAsal}'),
            _Keterangan(ikon: Icons.schedule, teks: a.waktu == null ? 'Waktu -' : formatHadir(a.waktu!, widget.mulai)),
            _Keterangan(ikon: Icons.star_outline, teks: 'Poin dasar ${a.poinDasar}'),
            if (widget.bacaSaja) _Keterangan(ikon: Icons.add_circle_outline, teks: 'Bonus ${a.poinBonus}'),
            if (a.lintasKelas) const Label('Lintas kelas', nada: Nada.peringatan),
            if (a.manual) const Label('Dicatat manual', nada: Nada.info),
            if (tanpaBonus?.label case final label?) Label(label, nada: Nada.peringatan),
          ],
        ),
        if (tanpaBonus != null && !widget.bacaSaja) ...[
          const SizedBox(height: Jarak.s1),
          Text(tanpaBonus.keterangan, style: tema.textTheme.bodySmall),
        ],
      ],
    );
    if (widget.bacaSaja) {
      return Card(child: Padding(padding: const EdgeInsets.all(Jarak.s4), child: info));
    }
    final aksi = Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (tanpaBonus == null)
          SizedBox(
            width: 120,
            // Simpul sendiri supaya nama kolomnya tidak menyatu dengan teks kartu, jadi nama pesertanya ikut disebut.
            child: Semantics(
              container: true,
              child: TextField(
                controller: _pengendali,
                focusNode: _fokus,
                enabled: !widget.sibuk,
                keyboardType: TextInputType.number,
                // Koma dan minus dibiarkan terketik lalu ditolak: membuangnya diam-diam mengubah "2,5" menjadi 25.
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.\-]'))],
                maxLength: 3,
                decoration: InputDecoration(
                  label: Text('Bonus', semanticsLabel: 'Bonus ${widget.nama}'),
                  counterText: '',
                  isDense: false,
                  errorText: salah && widget.ditolak ? 'Isi 0 sampai ${widget.bonusMaks}' : null,
                  enabledBorder: salah ? const OutlineInputBorder(borderRadius: Sudut.rSedang, borderSide: BorderSide(color: Warna.salah, width: 2)) : null,
                  suffixIcon: salah ? const Icon(Icons.error_outline, color: Warna.salah, semanticLabel: 'Bonus tidak valid') : null,
                ),
                onChanged: (v) {
                  setState(() {});
                  widget.padaUbah(v);
                },
              ),
            ),
          ),
        if (widget.menghapus)
          const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
        else
          TextButton.icon(
            onPressed: widget.sibuk ? null : widget.padaHapus,
            icon: const Icon(Icons.delete_outline),
            label: Text('Hapus hadir', semanticsLabel: 'Hapus hadir ${widget.nama}'),
            style: TextButton.styleFrom(foregroundColor: Warna.salah, minimumSize: const Size(48, 48)),
          ),
      ],
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s3, Jarak.s3),
        // Layar lebar: nama dan keterangan di kiri, kolom bonus dan hapus di kanan. Sempit: bertumpuk.
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth >= MediaQuery.textScalerOf(context).scale(520)
              ? Row(
                  children: [
                    Expanded(child: info),
                    const SizedBox(width: Jarak.s3),
                    aksi,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [info, const SizedBox(height: Jarak.s3), aksi],
                ),
        ),
      ),
    );
  }
}

/// Satu keterangan kecil berikon dalam baris redup daftar hadir.
class _Keterangan extends StatelessWidget {
  const _Keterangan({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(child: Icon(ikon, size: 14, color: Warna.teksRedup)),
      const SizedBox(width: Jarak.s1),
      Flexible(child: Text(teks, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}
