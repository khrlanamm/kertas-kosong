import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show StatusPendaftar;
import '../../../layanan/bimbel/fungsi_bimbel.dart' show ItemSlot;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show HasilAturSlot;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/penempatan.dart';
import '../../../util/bimbel/sebutan_id.dart';
import '../../../widget/saringan.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'jadwal/kesiapan_provider.dart' show penyegarKesiapan;
import 'penempatan/panel_peringatan.dart';
import 'penempatan/papan.dart';
import 'penempatan/pemilih_orang.dart';
import 'penempatan/sel_penempatan.dart';
import 'widget_program.dart' show KepalaLangkah, LaporBerubah, programBacaSaja;

/// Langkah "Penempatan" (bimbel): matriks mapel x [tentor tiap kelas, fasilitator]. Isian disimpan sekaligus lewat `aturSlot`
/// (semua-atau-tidak). Hanya tersedia setelah pertemuan dibuat di langkah Struktur.
class LangkahPenempatan extends ConsumerStatefulWidget {
  const LangkahPenempatan({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<LangkahPenempatan> createState() => _LangkahPenempatanState();
}

class _LangkahPenempatanState extends ConsumerState<LangkahPenempatan> with LaporBerubah<LangkahPenempatan> {
  final PapanPenempatan _papan = PapanPenempatan();
  List<Slot>? _slotTerakhir;

  /// Nama semua orang yang pernah tampil di langkah ini. Pendaftar yang ditolak tidak ikut dibaca (A-84), padahal ia bisa masih
  /// ada di isian yang belum disimpan.
  final Map<String, String> _namaDikenal = {};

  /// Isian dari "Saran penempatan"; ada selama belum ada perubahan lain (hanya pengisian awal yang bisa dibatalkan). `semula`:
  /// sejak diisi sudah sama dengan yang tersimpan, karena orangnya tadi dihapus admin dari sel itu.
  List<({String slotId, String peran, List<String> uid, bool semula})>? _isianSaran;
  String _pesanSaran = '';
  String? _infoSaran;

  bool _sibuk = false;
  GalatBimbel? _galat;
  HasilAturSlot? _hasilSimpan;

  /// Saringan baris matriks (satu baris per mapel): `semua`, `kosong` (ada sel belum diisi), atau `diubah` (belum disimpan).
  String _saring = 'semua';

  String _nama(String uid) => _namaDikenal[uid] ?? orangTidakTerdaftar;

  /// Jalankan [ubah] pada papan. Catatan tentang isian sebelumnya tidak berlaku lagi.
  void _ubah(VoidCallback ubah) {
    setState(() {
      _isianSaran = null;
      _infoSaran = null;
      _hasilSimpan = null;
      _galat = null;
      ubah();
    });
  }

  void _bukaStruktur() {
    final router = GoRouter.maybeOf(context);
    if (router != null) router.go(Rute.adminProgramEditor(widget.programId, langkah: 'struktur'));
  }

  /// [sebutan] sel di judul pemilih, mis. "tentor kelas A, Penalaran Umum".
  Future<void> _pilih(
    ProgramBimbel p,
    SelMatriks sel,
    String mapelId,
    String sebutan,
    List<SlotPenempatan> urut,
    List<KandidatPenempatan> kandidat,
    List<PendaftarProgram> pendaftar,
  ) async {
    if (sel.slotIds.isEmpty) return;
    final dasar = _papan.dasar; // Isi server bisa berganti selagi pemilih terbuka.
    final target = (slotId: sel.slotIds.first, peran: sel.jenis);
    // Fasilitator yang baru memegang sebagian kelas mapelnya boleh dipilih lagi untuk semua kelasnya.
    final sudahDiSel = !sel.seragam && sel.uid.length == 1 ? const <String>[] : sel.uid;
    final calon = [for (final k in kandidatTersedia(urut, kandidat, target)) if (!sudahDiSel.contains(k.uid)) k];
    final menunggu = pendaftar.where((d) => d.peran.nilai == sel.jenis && d.status == StatusPendaftar.menunggu).length;
    final peran = PeranProgram.dari(sel.jenis).label.toLowerCase();
    final adaDiterima = kandidat.any((k) => k.peran == sel.jenis && k.status == 'diterima');
    final uid = await pilihOrangPenempatan(
      context,
      judul: '${sel.uid.length > 1 ? 'Tambah' : 'Pilih'} $sebutan',
      mapelId: mapelId,
      program: p,
      kandidat: calon,
      sudahDitempatkan: kandidatSudahDitempatkan(urut, kandidat, target),
      pesanKosong: adaDiterima ? 'Semua $peran yang diterima sudah ditempatkan.' : 'Belum ada $peran yang diterima. Terima pendaftarnya di langkah Pendaftar.',
      jumlahMenunggu: menunggu,
    );
    if (uid == null || !mounted) return;
    _ubah(() => _papan.atur(sel.slotIds, sel.jenis, sel.uid.length <= 1 ? [uid] : [...sel.uid, uid], dasar: dasar));
  }

  void _hapus(SelMatriks sel, String uid) => _ubah(() => _papan.atur(sel.slotIds, sel.jenis, [for (final u in sel.uid) if (u != uid) u]));

  void _saran(List<SlotPenempatan> urut, List<KandidatPenempatan> kandidat) {
    final hasil = saranPenempatan(urut, kandidat);
    if (hasil.terisi == 0) {
      setState(() => _infoSaran = 'Belum ada saran: tidak ada orang yang belum ditempatkan dan memilih mapel sel yang masih kosong.');
      return;
    }
    final isian = [
      for (final (i, s) in hasil.slot.indexed)
        for (final peran in peranStaf)
          if (!samaIsi(isiPeran(s, peran), isiPeran(urut[i], peran))) (slotId: s.id, peran: peran, uid: isiPeran(s, peran)),
    ];
    _ubah(() {
      for (final i in isian) {
        _papan.atur([i.slotId], i.peran, i.uid);
      }
      _isianSaran = [for (final i in isian) (slotId: i.slotId, peran: i.peran, uid: i.uid, semula: !_papan.berubah(i.slotId, i.peran))];
      final perNomor = [
        for (var n = 1; n <= Kontrak.batasPilihanMapelMaks; n++)
          if (hasil.perNomor[n] case final jumlah?) '$jumlah ${teksPreferensi(n)}',
      ].join(', ');
      _pesanSaran = 'Saran diterapkan di ${hasil.terisi} sel ($perNomor). Periksa dulu, lalu simpan. Isian yang sudah kamu pilih tidak diubah.';
    });
  }

  /// Kosongkan lagi yang diisi saran, kecuali yang sementara itu sudah tersimpan atau diganti orang lain di server.
  void _batalkanSaran() {
    final isian = _isianSaran!;
    _ubah(() {
      for (final i in isian) {
        final s = _papan.isi[i.slotId];
        if (s == null) continue;
        if (_papan.berubah(s.id, i.peran) || (i.semula && samaIsi(isiPeran(s, i.peran), i.uid))) _papan.atur([s.id], i.peran, const []);
      }
    });
  }

  Future<void> _buang(int jumlah) async {
    final ya = await konfirmasi(context, judul: 'Buang perubahan?', isi: '$jumlah sel penempatan yang belum disimpan akan dibuang.', ya: 'Buang', bahaya: true);
    if (ya && mounted) _ubah(_papan.buang);
  }

  Future<void> _simpan(List<String> slotIds) async {
    List<String>? yangBerubah(Map<String, SlotPenempatan> papan, String id, String peran) => _papan.berubah(id, peran) ? isiPeran(papan[id]!, peran) : null;
    final item = [
      for (final id in slotIds)
        ItemSlot(
          slotId: id,
          tentor: yangBerubah(_papan.isi, id, Kontrak.peranTentor),
          fasilitator: yangBerubah(_papan.isi, id, Kontrak.peranFasilitator),
          dasar: (tentor: yangBerubah(_papan.dasar, id, Kontrak.peranTentor), fasilitator: yangBerubah(_papan.dasar, id, Kontrak.peranFasilitator)),
        ),
    ];
    final kiriman = [
      for (final id in slotIds)
        for (final peran in peranStaf)
          if (yangBerubah(_papan.isi, id, peran) case final uid?) (slotId: id, peran: peran, uid: uid),
    ];
    setState(() {
      _sibuk = true;
      _galat = null;
      _hasilSimpan = null;
    });
    final segarkanKesiapan = penyegarKesiapan(context, widget.programId);
    try {
      final hasil = await ref.read(fungsiBimbelProvider).aturSlot(widget.programId, item);
      segarkanKesiapan();
      if (!mounted) return;
      setState(() {
        _papan.tersimpan(slotIds);
        _hasilSimpan = hasil;
        _isianSaran = null;
        _infoSaran = null;
      });
      tampilkanPesan(context, 'Penempatan disimpan.');
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      if (galat.jawabanHilang) segarkanKesiapan();
      if (!mounted) return;
      if (galat.jawabanHilang) _papan.jawabanHilang(kiriman);
      setState(() => _galat = galat);
      // Isi server bisa sampai lebih dulu daripada galatnya.
      if (_papan.kirimanTersimpan()) {
        _ternyataTersimpan();
        return;
      }
      tampilkanPesan(context, galat.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  /// Simpanan yang jawabannya hilang terlihat di isi server. Kesiapan diperiksa lagi: pemeriksaan sebelumnya bisa mendahului simpanan itu.
  ///
  /// Galat di layar bisa milik kiriman sesudahnya. Yang ditolak karena selnya sudah berisi simpanan itu cukup disimpan lagi;
  /// penolakan lain tetap tampil beserta sebabnya.
  void _ternyataTersimpan() {
    if (!mounted) return;
    final sisa = _papan.adaBerubah;
    final galat = _galat;
    final tetap = sisa && galat != null && !galat.jawabanHilang && !galat.dataBerganti ? galat : null;
    setState(() {
      _galat = tetap;
      _isianSaran = null;
      _infoSaran = null;
    });
    penyegarKesiapan(context, widget.programId)();
    tampilkanPesan(
      context,
      [
        'Penempatan yang tadi dikirim ternyata sudah tersimpan.',
        if (tetap != null) 'Perubahan sesudahnya belum tersimpan: ${tetap.pesan}' else if (sisa) 'Perubahan sesudahnya belum, jadi simpan lagi.',
      ].join(' '),
      galat: tetap != null,
    );
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  Widget _kolom(Widget anak) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: Padding(padding: EdgeInsets.symmetric(horizontal: Jarak.tepi(context)), child: anak),
    ),
  );

  Widget _arahan() => ListView(
    children: [
      _kolom(
        Padding(
          padding: EdgeInsets.only(top: Jarak.tepi(context)),
          child: Kosong(
            ikon: Icons.account_tree_outlined,
            judul: 'Buat pertemuan dulu',
            pesan: 'Penempatan memakai slot kelas dan mapel yang dibuat bersama pertemuan. Buka langkah Struktur, lalu tekan tombol buat pertemuan.',
            aksi: FilledButton.icon(onPressed: _bukaStruktur, icon: const Icon(Icons.account_tree_outlined), label: const Text('Buka langkah Struktur')),
          ),
        ),
      ),
    ],
  );

  /// Sel yang semua slotnya sudah punya orang.
  bool _terisi(SelMatriks s) => s.slotIds.isNotEmpty && s.slotIds.every((id) => isiPeran(_papan.isi[id]!, s.jenis).isNotEmpty);

  /// Baris mapel yang masih punya sel belum terisi. Sel tanpa slot tidak dihitung.
  bool _kosong(BarisMatriks b) => b.sel.any((s) => s.slotIds.isNotEmpty && !_terisi(s));

  /// Baris mapel yang punya sel belum disimpan.
  bool _diubah(BarisMatriks b) => b.sel.any(_papan.selBerubah);

  /// Isi sel [s] yang juga diubah orang lain. [bolehTetap] false: isian admin tidak bisa dipertahankan (slot di luar struktur
  /// hanya menerima pengosongan).
  BentrokSel? _bentrok(SelMatriks s, {bool bolehTetap = true}) {
    if (!_papan.selBentrok(s)) return null;
    final isi = _papan.isiServer(s);
    return (
      pesan: isi.isEmpty ? 'Dikosongkan orang lain.' : 'Diubah orang lain menjadi ${isi.map(_nama).join(', ')}.',
      padaTerbaru: () => _ubah(() => _papan.pakaiServer(s.slotIds, s.jenis)),
      padaIsianku: bolehTetap ? () => _ubah(() => _papan.tetapPakaiIsian(s.slotIds, s.jenis)) : null,
    );
  }

  /// Yang dihitung sel yang terisi, bukan orang: satu orang boleh memegang beberapa sel (A-65).
  Widget _hitungan(List<BarisMatriks> baris) {
    Widget chip(String label, String peran) {
      final sel = [for (final b in baris) for (final s in b.sel) if (s.jenis == peran && s.slotIds.isNotEmpty) s];
      final terisi = sel.where(_terisi).length;
      final lengkap = terisi == sel.length;
      final nada = lengkap ? Nada.sukses : Nada.peringatan;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: Jarak.s2),
        decoration: BoxDecoration(color: nada.latar, border: Border.all(color: nada.garis), borderRadius: Sudut.rPil),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(lengkap ? Icons.check_circle_outline : Icons.pending_outlined, size: 18, color: nada.ikon),
            const SizedBox(width: Jarak.s2),
            Flexible(child: Text('$label $terisi/${sel.length}', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: nada.teks, fontWeight: FontWeight.w700))),
          ],
        ),
      );
    }

    return Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      children: [
        chip('Tentor', Kontrak.peranTentor),
        chip('Fasilitator', Kontrak.peranFasilitator),
      ],
    );
  }

  Widget _baris(
    ProgramBimbel p,
    BarisMatriks baris,
    List<String> kelasUrut,
    List<SlotPenempatan> urut,
    List<KandidatPenempatan> kandidat,
    List<PendaftarProgram> pendaftar,
    bool aktif,
  ) {
    final mapel = baris.mapel;
    final namaMapel = p.mapelId(mapel)?.nama ?? mapel;
    final peta = {for (final k in kandidat) k.uid: k};
    final lebarLayar = MediaQuery.textScalerOf(context).scale(14) / 14;
    Widget sel(int i) {
      final s = baris.sel[i];
      final tentor = s.jenis == Kontrak.peranTentor;
      final judul = tentor ? 'Tentor kelas ${s.kelas}' : 'Fasilitator';
      return SelPenempatan(
        kunci: tentor ? '${s.kelas}_$mapel' : 'fasilitator_$mapel',
        judul: judul,
        adaSlot: s.slotIds.isNotEmpty,
        berubah: _papan.selBerubah(s),
        bentrok: _bentrok(s),
        aktif: aktif && s.slotIds.isNotEmpty,
        tidakSeragam: !tentor && !s.seragam,
        orang: [
          for (final uid in s.uid)
            (
              uid: uid,
              nama: _nama(uid),
              cocok: peta[uid] == null || peta[uid]!.status != 'diterima' ? null : cocokPreferensi(peta[uid]!, mapel),
              nomor: peta[uid] == null ? null : nomorPilihan(peta[uid]!, mapel),
            ),
        ],
        padaPilih: () => _pilih(p, s, mapel, tentor ? 'tentor kelas ${s.kelas}, $namaMapel' : 'fasilitator $namaMapel', urut, kandidat, pendaftar),
        padaHapus: (uid) => _hapus(s, uid),
      );
    }

    return Card(
      key: ValueKey('baris-mapel-$mapel'),
      margin: const EdgeInsets.only(bottom: Jarak.s3),
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(namaMapel, style: Theme.of(context).textTheme.titleMedium)),
            const SizedBox(height: Jarak.s3),
            LayoutBuilder(
              builder: (context, c) {
                final lebar = c.maxWidth >= 720 && lebarLayar <= 1.3;
                final anak = [for (var i = 0; i < baris.sel.length; i++) sel(i)];
                if (lebar) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < anak.length; i++) ...[if (i > 0) const SizedBox(width: Jarak.s2), Expanded(child: anak[i])],
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < anak.length; i++) ...[if (i > 0) const SizedBox(height: Jarak.s2), anak[i]],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  static List<SelMatriks> _selLuar(SlotPenempatan s) => [
    for (final peran in peranStaf) (jenis: peran, kelas: s.kelas, slotIds: [s.id], uid: isiPeran(s, peran), seragam: true),
  ];

  /// Slot yang kelas atau mapelnya sudah dihapus dari struktur tetapi masih berisi orang (A-206). Orangnya hanya bisa
  /// dikeluarkan; server menolak orang baru di slot ini.
  Widget _kartuLuar(ProgramBimbel p, SlotPenempatan s, bool aktif) {
    Widget sel(SelMatriks x) => SelPenempatan(
      kunci: 'luar-${s.id}-${x.jenis}',
      judul: x.jenis == Kontrak.peranTentor ? 'Tentor kelas ${s.kelas}' : 'Fasilitator',
      adaSlot: true,
      berubah: _papan.selBerubah(x),
      bentrok: _bentrok(x, bolehTetap: false),
      aktif: aktif,
      orang: [for (final u in x.uid) (uid: u, nama: _nama(u), cocok: null, nomor: null)],
      padaHapus: (u) => _hapus(x, u),
    );
    return Card(
      key: ValueKey('slot-luar-${s.id}'),
      margin: const EdgeInsets.only(bottom: Jarak.s3),
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text('Kelas ${s.kelas}, ${p.mapelId(s.mapel)?.nama ?? s.mapel}', style: Theme.of(context).textTheme.titleMedium)),
            const SizedBox(height: Jarak.s2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 20, color: Warna.raguTeks),
                const SizedBox(width: Jarak.s2),
                Expanded(child: Text('Tidak ada lagi di struktur${programBacaSaja(p) ? '.' : ', keluarkan orangnya.'}')),
              ],
            ),
            for (final x in _selLuar(s))
              if (isiPeran(_papan.dasar[s.id]!, x.jenis).isNotEmpty) ...[const SizedBox(height: Jarak.s2), sel(x)],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    final slotAsync = ref.watch(slotProgramProvider(widget.programId));
    final pendaftarAsync = ref.watch(pendaftarProgramProvider(widget.programId));
    return program.when(
      loading: () => const Memuat(pesan: 'Memuat program'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
      data: (p) {
        if (p == null) return const PesanGalat('Program tidak ditemukan.');
        if (!p.bimbel) {
          return ListView(children: [_kolom(Padding(padding: EdgeInsets.only(top: Jarak.tepi(context)), child: const Kosong(ikon: Icons.grid_view, judul: 'Tidak berlaku untuk seminar', pesan: 'Penempatan tentor dan fasilitator hanya untuk program bimbel.')))]);
        }
        if (!p.pertemuanDibuat) return _arahan();
        return slotAsync.when(
          loading: () => const Memuat(pesan: 'Memuat penempatan'),
          error: (e, _) => PesanGalat('Penempatan belum bisa dimuat. ${GalatBimbel.dari(e).pesan}', ulangi: () => ref.invalidate(slotProgramProvider(widget.programId))),
          data: (slot) => slot.isEmpty ? _arahan() : pendaftarAsync.when(
            loading: () => const Memuat(pesan: 'Memuat pendaftar'),
            error: (e, _) => PesanGalat('Pendaftar belum bisa dimuat. ${GalatBimbel.dari(e).pesan}', ulangi: () => ref.invalidate(pendaftarProgramProvider(widget.programId))),
            data: (pendaftar) => _isi(p, slot, pendaftar),
          ),
        );
      },
    );
  }

  Widget _isi(ProgramBimbel p, List<Slot> slot, List<PendaftarProgram> pendaftar) {
    if (!identical(slot, _slotTerakhir)) {
      _papan.sinkron(slot);
      _slotTerakhir = slot;
      if (!_sibuk && _papan.kirimanTersimpan()) WidgetsBinding.instance.addPostFrameCallback((_) => _ternyataTersimpan());
    }

    // Urutan tampilan: mapel lalu kelas menurut program.
    final kelasUrut = p.kelas;
    final mapelUrut = [for (final m in p.mapel) m.id];
    final urut = [
      for (final m in mapelUrut)
        for (final k in kelasUrut)
          ?_papan.isi.values.where((s) => s.kelas == k && s.mapel == m).firstOrNull,
    ];
    // Slot di luar struktur (belum diselaraskan) tidak ikut matriks, target, dan saran; tampil hanya bila tersimpan berisi orang.
    bool berisi(SlotPenempatan? s) => s != null && (s.tentor.isNotEmpty || s.fasilitator.isNotEmpty);
    final luar = [
      for (final s in _papan.isi.values)
        if (!(kelasUrut.contains(s.kelas) && mapelUrut.contains(s.mapel)) && berisi(_papan.dasar[s.id])) s,
    ];
    final kandidat = kandidatDari(pendaftar, slot, lokal: _papan.isi.values, namaDikenal: _namaDikenal);
    _namaDikenal.addAll({for (final k in kandidat) if (k.nama != orangTidakTerdaftar) k.uid: k.nama});
    final bacaSaja = programBacaSaja(p);
    final hasil = periksaPenempatan(slot: urut, kandidat: kandidat);
    final adaKeras = hasil.peringatan.any((x) => !x.lunak);
    final aktif = !bacaSaja && !_sibuk;
    final matriksBaris = matriks(urut, kelasUrut: kelasUrut, mapelUrut: mapelUrut);
    // Yang dihitung di layar adalah sel yang terlihat: satu sel fasilitator mewakili semua kelas mapelnya.
    final semuaSel = [for (final b in matriksBaris) ...b.sel, for (final s in luar) ..._selLuar(s)];
    final jumlahBerubah = semuaSel.where(_papan.selBerubah).length;
    final jumlahBentrok = semuaSel.where(_papan.selBentrok).length;
    final slotBerubah = [
      for (final s in [...urut, ...luar])
        if (peranStaf.any((peran) => _papan.berubah(s.id, peran))) s.id,
    ];
    laporBerubah(jumlahBerubah > 0);
    final bisaSaran = aktif && hitungSelKosong(urut) > 0;
    String ramah(String pesan) => pesanRamah(pesan, p);
    // Simpan menunggu sel yang juga diubah orang lain, jadi barisnya tampil di filter mana pun.
    final barisTampil = [
      for (final b in matriksBaris)
        if (_saring == 'semua' || (_saring == 'kosong' && _kosong(b)) || (_saring == 'diubah' && _diubah(b)) || b.sel.any(_papan.selBentrok)) b,
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: Jarak.s8),
      children: [
        _kolom(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: Jarak.tepi(context)),
              const KepalaLangkah(
                judul: 'Penempatan',
                keterangan: 'Pilih tentor tiap kelas dan fasilitator tiap mapel dari pendaftar yang sudah diterima. Fasilitator berlaku untuk semua kelas pada mapel itu.',
              ),
              if (bacaSaja) ...[
                const Spanduk(ikon: Icons.lock_outline, pesan: 'Program ini sudah selesai. Penempatan hanya bisa dibaca.'),
                const SizedBox(height: Jarak.s4),
              ],
              _hitungan(matriksBaris),
              const SizedBox(height: Jarak.s4),
              PanelPeringatanPenempatan(peringatan: hasil.peringatan, ramah: ramah),
              const SizedBox(height: Jarak.s4),
              if (!bacaSaja)
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('tombol-saran'),
                      onPressed: bisaSaran ? () => _saran(urut, kandidat) : null,
                      icon: const Icon(Icons.auto_fix_high),
                      label: const Text('Saran penempatan'),
                    ),
                    if (jumlahBerubah > 0)
                      OutlinedButton.icon(onPressed: aktif ? () => _buang(jumlahBerubah) : null, icon: const Icon(Icons.undo), label: const Text('Buang perubahan')),
                    FilledButton.icon(
                      key: const ValueKey('tombol-simpan'),
                      onPressed: aktif && jumlahBerubah > 0 && jumlahBentrok == 0 && !adaKeras ? () => _simpan(slotBerubah) : null,
                      icon: _sibuk ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                      label: Text(_sibuk ? 'Menyimpan' : 'Simpan penempatan'),
                    ),
                    if (jumlahBerubah > 0)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.edit_note, size: 20, color: Warna.raguTeks),
                          const SizedBox(width: Jarak.s1),
                          Flexible(child: Text('Belum disimpan ($jumlahBerubah sel)', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Warna.raguTeks, fontWeight: FontWeight.w700))),
                        ],
                      ),
                  ],
                ),
              if (adaKeras && !bacaSaja)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s2),
                  child: Text('Simpan dinonaktifkan sampai peringatan yang harus diperbaiki selesai.', style: Theme.of(context).textTheme.bodySmall),
                ),
              if (jumlahBentrok > 0 && !bacaSaja)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s2),
                  child: Semantics(
                    liveRegion: true,
                    child: Text('Simpan menunggu: $jumlahBentrok sel juga diubah orang lain. Pilih dulu isinya di sel yang bertanda.', style: Theme.of(context).textTheme.bodySmall),
                  ),
                ),
              if (_isianSaran != null) ...[
                const SizedBox(height: Jarak.s3),
                Spanduk(
                  key: const ValueKey('spanduk-saran'),
                  ikon: Icons.auto_fix_high,
                  pesan: _pesanSaran,
                  aksi: Wrap(
                    spacing: Jarak.s2,
                    runSpacing: Jarak.s2,
                    children: [
                      OutlinedButton.icon(onPressed: aktif ? _batalkanSaran : null, icon: const Icon(Icons.undo), label: const Text('Batalkan saran')),
                      // Menutup catatan tidak membuang saran yang sudah diterapkan; hanya Batalkan saran yang tidak bisa lagi.
                      TextButton(key: const ValueKey('tutup-saran'), onPressed: () => setState(() => _isianSaran = null), child: const Text('Tutup')),
                    ],
                  ),
                ),
              ],
              if (_infoSaran != null) ...[
                const SizedBox(height: Jarak.s3),
                Spanduk(
                  key: const ValueKey('info-saran'),
                  ikon: Icons.info_outline,
                  pesan: _infoSaran!,
                  aksi: TextButton(key: const ValueKey('tutup-info-saran'), onPressed: () => setState(() => _infoSaran = null), child: const Text('Tutup')),
                ),
              ],
              if (_galat != null) ...[
                const SizedBox(height: Jarak.s3),
                Semantics(liveRegion: true, child: Spanduk(key: const ValueKey('galat-simpan'), ikon: Icons.error_outline, nada: Nada.bahaya, pesan: _galat!.pesan)),
              ],
              if (_hasilSimpan != null) ...[
                const SizedBox(height: Jarak.s3),
                Semantics(
                  liveRegion: true,
                  child: Spanduk(
                    key: const ValueKey('hasil-simpan'),
                    ikon: Icons.check_circle_outline,
                    nada: Nada.sukses,
                    pesan: [
                      'Tersimpan.',
                      if (_hasilSimpan!.peringatan.isNotEmpty) 'Catatan:',
                      for (final w in _hasilSimpan!.peringatan) '• ${ramah(w)}',
                    ].join('\n'),
                    aksi: TextButton(key: const ValueKey('tutup-hasil-simpan'), onPressed: () => setState(() => _hasilSimpan = null), child: const Text('Tutup')),
                  ),
                ),
              ],
              const SizedBox(height: Jarak.s4),
              for (final s in luar) _kartuLuar(p, s, aktif),
              ChipSaring<String>(
                awalanKunci: 'saring-penempatan',
                pilihan: [
                  PilihanSaring('semua', 'Semua mapel', jumlah: matriksBaris.length),
                  PilihanSaring('kosong', 'Belum lengkap', jumlah: matriksBaris.where(_kosong).length),
                  PilihanSaring('diubah', 'Diubah', jumlah: matriksBaris.where(_diubah).length),
                ],
                terpilih: _saring,
                padaPilih: (v) => setState(() => _saring = v),
              ),
              const SizedBox(height: Jarak.s3),
              if (barisTampil.isEmpty)
                KosongSaring(
                  padaReset: () => setState(() => _saring = 'semua'),
                  pesan: _saring == 'kosong' ? 'Semua sel sudah diisi. Pilih Semua mapel.' : 'Belum ada perubahan. Pilih Semua mapel.',
                ),
            ],
          ),
        ),
        for (final b in barisTampil) _kolom(_baris(p, b, kelasUrut, urut, kandidat, pendaftar, aktif)),
      ],
    );
  }
}
