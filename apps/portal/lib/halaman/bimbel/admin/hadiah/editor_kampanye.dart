import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../../tema.dart';
import '../../../../util/waktu.dart' show formatAngka;
import '../../../../widget/bilah_aksi.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../pemantauan/penyedia.dart' show namaBerkasAman, unduhCsv;
import '../widget_program.dart' show LaporBerubah, formatterAngka;
import 'dialog_tryout.dart';
import 'susunan_hadiah.dart';

/// Editor satu kampanye poin: judul, keterangan, dan penerima beserta poinnya. [kampanye] null = kampanye baru dengan id
/// [idKampanye] (dibuat pemanggil; dipakai ulang saat menyimpan lagi, jadi pembuatan idempoten). [padaSelesai] dipanggil
/// saat admin kembali ke daftar.
///
/// Kembali ke daftar, Simpan, dan Batalkan kampanye ada di bilah atas yang tetap terlihat saat daftar penerima yang
/// panjang digulir. Butuh tinggi terbatas (isi bergulir sendiri).
///
/// Isinya mengikuti server selama belum diubah di layar ini ([ikutiServer], [_EditorKampanyeState._ikutiKepala]), jadi Simpan tidak
/// mengembalikan perubahan dari perangkat lain yang membuka kampanye yang sama.
class EditorKampanye extends ConsumerStatefulWidget {
  const EditorKampanye({super.key, required this.programId, required this.idKampanye, this.kampanye, required this.padaSelesai});

  final String programId;
  final String idKampanye;
  final Kampanye? kampanye;
  final VoidCallback padaSelesai;

  @override
  ConsumerState<EditorKampanye> createState() => _EditorKampanyeState();
}

class _EditorKampanyeState extends ConsumerState<EditorKampanye> with LaporBerubah<EditorKampanye> {
  /// Lebar isian, dan isi bilah di atasnya.
  static const double _lebarIsi = 900;

  late final TextEditingController _judul = TextEditingController(text: widget.kampanye?.judul ?? '');
  late final TextEditingController _keterangan = TextEditingController(text: widget.kampanye?.keterangan ?? '');
  late SumberKampanye? _sumber = widget.kampanye?.sumber;

  /// Judul, keterangan, dan sumber yang terakhir tersimpan (null = kampanye belum dibuat di server).
  late ({String judul, String keterangan, SumberKampanye? sumber})? _kepalaTersimpan = widget.kampanye == null
      ? null
      : (judul: widget.kampanye!.judul, keterangan: widget.kampanye!.keterangan, sumber: widget.kampanye!.sumber);

  List<BarisPenerima> _baris = [];
  final Map<String, TextEditingController> _poin = {};
  final Map<String, TextEditingController> _catatan = {};
  final Map<String, GlobalKey> _kunciBaris = {};
  final GlobalKey _kunciAtas = GlobalKey();

  /// Hadiah tersimpan yang terakhir diikuti [_baris]. Perubahan dihitung terhadap ini, bukan terhadap aliran langsung: hadiah
  /// dari perangkat lain yang belum masuk ke baris akan terbaca sebagai dikeluarkan di sini.
  List<Hadiah> _dasar = const [];

  /// Baris sudah diisi dari hadiah tersimpan (sekali, saat pertama dimuat).
  bool _terisi = false;
  bool _dicoba = false;
  bool _sibuk = false;
  String? _galatKirim;
  /// Penerima yang dilewati server pada penyimpanan terakhir, dengan nama saat itu.
  List<({String nama, String alasan})> _dilewati = const [];

  /// Daftar orang dilewati dibuka penuh. Tertutup, hanya [_dilewatiMaks] baris pertama yang tampil.
  bool _semuaDilewati = false;
  static const int _dilewatiMaks = 5;

  bool get _baru => _kepalaTersimpan == null;
  bool get _dibatalkan => widget.kampanye?.dibatalkan ?? false;

  ({String programId, String idKampanye}) get _kunci => (programId: widget.programId, idKampanye: widget.idKampanye);

  @override
  void didUpdateWidget(EditorKampanye lama) {
    super.didUpdateWidget(lama);
    if (widget.kampanye case final kini?) _ikutiKepala(lama.kampanye, kini);
    // Kampanye yang baru saja dibatalkan tidak bisa diubah lagi: yang tampil hanya hadiah yang masih tersimpan.
    if (_terisi && _dibatalkan && !(lama.kampanye?.dibatalkan ?? false)) _ikuti(_dasar);
  }

  @override
  void dispose() {
    _judul.dispose();
    _keterangan.dispose();
    for (final c in [..._poin.values, ..._catatan.values]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------------------------
  // Keadaan baris

  void _aturBaris(List<BarisPenerima> baris) {
    _baris = baris;
    for (final b in baris) {
      final poin = _poin.putIfAbsent(b.uid, TextEditingController.new);
      // Isian yang bukan bilangan bulat ("2,5") terbaca sebagai null: biarkan seperti yang diketik.
      if (int.tryParse(poin.text.trim()) != b.poin) poin.text = b.poin?.toString() ?? '';
      final catatan = _catatan.putIfAbsent(b.uid, TextEditingController.new);
      if (catatan.text != b.catatan) catatan.text = b.catatan;
    }
  }

  /// Baris menurut isi kolom sekarang.
  List<BarisPenerima> get _barisKini => [
    for (final b in _baris) (uid: b.uid, nama: b.nama, kelas: b.kelas, poin: int.tryParse(_poin[b.uid]?.text.trim() ?? ''), catatan: _catatan[b.uid]?.text ?? ''),
  ];

  /// Judul, keterangan, dan tryout yang tersimpan berganti dari [lama] menjadi [kini], karena disimpan di sini atau di perangkat
  /// lain. Yang belum diubah di layar ini mengikutinya.
  void _ikutiKepala(Kampanye? lama, Kampanye kini) {
    if (lama?.judul == kini.judul && lama?.keterangan == kini.keterangan && lama?.sumber == kini.sumber) return;
    final t = _kepalaTersimpan;
    if (t != null) {
      if (_judul.text.trim() == t.judul && t.judul != kini.judul) _judul.text = kini.judul;
      if (_keterangan.text.trim() == t.keterangan && t.keterangan != kini.keterangan) _keterangan.text = kini.keterangan;
      if (_sumber == t.sumber) _sumber = kini.sumber;
    }
    _kepalaTersimpan = (judul: kini.judul, keterangan: kini.keterangan, sumber: kini.sumber);
  }

  /// Hadiah tersimpan menjadi [server], karena disimpan di sini atau di perangkat lain.
  void _ikuti(List<Hadiah> server) {
    final peserta = pesertaDiterima(ref.read(pendaftarProgramProvider(widget.programId)).value ?? const []);
    _aturBaris(_dibatalkan ? barisDariHadiah(server, peserta) : ikutiServer(dasar: _dasar, server: server, baris: _barisKini, peserta: peserta));
    _dasar = server;
  }

  void _hapusBaris(String uid) => setState(() => _baris = [for (final b in _baris) if (b.uid != uid) b]);

  bool _kepalaBerubah() {
    final t = _kepalaTersimpan;
    if (t == null) return true;
    return t.judul != _judul.text.trim() || t.keterangan != _keterangan.text.trim() || t.sumber != _sumber;
  }

  /// Kampanye baru sudah diisi sesuatu (judul, keterangan, tryout, atau penerima).
  bool get _adaIsian => _judul.text.trim().isNotEmpty || _keterangan.text.trim().isNotEmpty || _sumber != null || _baris.isNotEmpty;

  /// Yang dilaporkan ke editor program: kampanye baru begitu diisi, kampanye tersimpan bila berbeda dengan server, dan
  /// kampanye yang dibatalkan tidak pernah (tidak bisa diubah lagi).
  bool _perluDisimpan() => !_dibatalkan && (_baru ? _adaIsian : _berubah());

  bool _berubah() => _kepalaBerubah() || perubahanHadiah(_dasar, _barisKini).isNotEmpty || _barisKini.any((b) => galatPoin(b.poin) != null);

  // ---------------------------------------------------------------------------------------------
  // Aksi

  Future<void> _tambahPeserta(List<PendaftarProgram> peserta) async {
    final ada = {for (final b in _baris) b.uid};
    final calon = [for (final p in peserta) if (!ada.contains(p.uid)) p];
    final dipilih = await showDialog<List<PendaftarProgram>>(context: context, builder: (_) => _DialogPilihPeserta(calon: calon));
    if (dipilih == null || dipilih.isEmpty || !mounted) return;
    setState(() => _aturBaris(gabungBaris(_barisKini, [for (final p in dipilih) (uid: p.uid, nama: p.nama, kelas: p.kelas, poin: null, catatan: '')])));
  }

  Future<void> _isiSama() async {
    final poin = await showDialog<int>(context: context, builder: (_) => const _DialogPoinSama());
    if (poin == null || !mounted) return;
    setState(() => _aturBaris([for (final b in _barisKini) (uid: b.uid, nama: b.nama, kelas: b.kelas, poin: poin, catatan: b.catatan)]));
  }

  Future<void> _dariTryout(List<PendaftarProgram> peserta) async {
    final hasil = await tampilkanDialogTryout(context, programId: widget.programId, peserta: peserta);
    if (hasil == null || !mounted) return;
    setState(() {
      _aturBaris(gabungBaris(_barisKini, hasil.baris));
      _sumber ??= hasil.sumber;
      if (_judul.text.trim().isEmpty) _judul.text = 'Juara ${hasil.sumber.judulUjian}'.trim();
    });
  }

  /// Perlihatkan puncak isian. Judul, galat kirim, dan orang yang dilewati ada di sana, sedangkan tombol Simpan tetap terlihat saat
  /// daftar penerima digulir.
  void _keAtas() => _tunjukkan(_kunciAtas, posisi: 0);

  /// Sesudah frame berikutnya: tanda merah dan spanduk yang baru muncul ikut dihitung.
  void _tunjukkan(GlobalKey? kunci, {required double posisi}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => tunjukkanDiLayar(kunci?.currentContext, posisi: posisi));

  Future<void> _simpan() async {
    if (_sibuk) return;
    setState(() => _dicoba = true);
    final salahKepala = galatKepala(judul: _judul.text, keterangan: _keterangan.text);
    if (salahKepala.isNotEmpty) {
      tampilkanPesan(context, salahKepala.first, galat: true);
      _keAtas();
      return;
    }
    for (final (salah, pesan) in [
      ([for (final b in _barisKini) if (galatPoin(b.poin) != null) b], pesanPenerimaSalah),
      ([for (final b in _barisKini) if (galatCatatan(b.catatan) != null) b], pesanCatatanPanjang),
    ]) {
      if (salah.isEmpty) continue;
      tampilkanPesan(context, pesan([for (final b in salah) b.nama]), galat: true);
      _tunjukkan(_kunciBaris[salah.first.uid], posisi: 0.3);
      return;
    }
    setState(() {
      _sibuk = true;
      _galatKirim = null;
      _dilewati = const [];
      _semuaDilewati = false;
    });
    final fungsi = ref.read(fungsiBimbelProvider);
    try {
      if (_kepalaBerubah()) {
        final tersimpanSumber = _kepalaTersimpan?.sumber;
        await fungsi.simpanKampanye(
          programId: widget.programId,
          idKampanye: widget.idKampanye,
          judul: _judul.text.trim(),
          keterangan: _keterangan.text.trim(),
          sumber: _sumber,
          hapusSumber: _sumber == null && tersimpanSumber != null,
        );
        _kepalaTersimpan = (judul: _judul.text.trim(), keterangan: _keterangan.text.trim(), sumber: _sumber);
      }
      final kini = _barisKini;
      final ubah = perubahanHadiah(_dasar, kini);
      var hasil = const HasilAturHadiah();
      if (ubah.isNotEmpty) hasil = await fungsi.aturHadiahSemua(widget.programId, widget.idKampanye, ubah);
      if (!mounted) return;
      // Yang dilewati dan belum pernah tersimpan dikeluarkan dari daftar supaya tidak terus tampil sebagai perubahan.
      final lewat = {for (final d in hasil.dilewati) d.uid};
      final adaTersimpan = {for (final h in _dasar) h.uid};
      setState(() {
        _sibuk = false;
        _dilewati = [for (final d in hasil.dilewati) (nama: kini.where((b) => b.uid == d.uid).firstOrNull?.nama ?? d.uid, alasan: d.alasan)];
        // Baris sekarang, bukan [kini]: penerima dari perangkat lain bisa masuk selama menunggu.
        _aturBaris([for (final b in _barisKini) if (!lewat.contains(b.uid) || adaTersimpan.contains(b.uid)) b]);
      });
      tampilkanPesan(context, ubah.isEmpty ? 'Kampanye disimpan.' : 'Kampanye disimpan. ${hasil.diperbarui} penerima diperbarui.');
      if (_dilewati.isNotEmpty) _keAtas();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        _galatKirim = GalatBimbel.dari(e).pesan;
      });
      _keAtas();
    }
  }

  Future<void> _batalkan() async {
    if (_sibuk) return;
    final ya = _dibatalkan
        ? await konfirmasi(
            context,
            judul: 'Lanjutkan pembatalan?',
            isi: 'Lanjutkan menarik hadiah yang tersisa dari kampanye ini.',
            ya: 'Lanjutkan',
            tidak: 'Nanti',
            bahaya: true,
          )
        : await konfirmasi(
            context,
            judul: 'Batalkan kampanye?',
            isi: _dasar.isEmpty
                ? 'Kampanye ini belum punya penerima yang tersimpan. Kampanye yang dibatalkan tidak bisa diaktifkan lagi.'
                : 'Poin hadiah dari kampanye ini ditarik dari ${_dasar.length} penerima dan peringkat ikut berubah. Daftar penerimanya '
                      'ikut hilang, jadi unduh dulu bila masih diperlukan. Bila poin penerima pernah dikurangi lewat koreksi, totalnya bisa '
                      'turun di bawah 0 dan tampil sebagai 0. Kampanye yang dibatalkan tidak bisa diaktifkan lagi.',
            ya: 'Batalkan kampanye',
            tidak: 'Tidak',
            bahaya: true,
          );
    if (!ya || !mounted) return;
    setState(() {
      _sibuk = true;
      _galatKirim = null;
    });
    try {
      final h = await ref.read(fungsiBimbelProvider).batalkanKampanyeSemua(widget.programId, widget.idKampanye);
      if (!mounted) return;
      setState(() => _sibuk = false);
      if (h.selesai) {
        tampilkanPesan(context, 'Kampanye dibatalkan. ${h.ditarik} hadiah ditarik.');
        widget.padaSelesai();
      } else {
        setState(() => _galatKirim = 'Sebagian hadiah belum ditarik (${h.ditarik} sudah). Tekan tombol pembatalan lagi untuk melanjutkan.');
        _keAtas();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        _galatKirim = GalatBimbel.dari(e).pesan;
      });
      _keAtas();
    }
  }

  Future<void> _kembali() async {
    if (_sibuk) return;
    if (_perluDisimpan()) {
      final ya = await konfirmasi(context, judul: 'Buang perubahan?', isi: 'Perubahan kampanye ini belum disimpan.', ya: 'Buang', bahaya: true);
      if (!ya || !mounted) return;
    }
    widget.padaSelesai();
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  /// Kampanye dibatalkan, tetapi masih ada hadiah yang belum ditarik (atau penghitung lamanya belum nol).
  bool get _batalBelumTuntas => _dibatalkan && (_dasar.isNotEmpty || widget.kampanye!.jumlahPenerima > 0);

  /// Server menandai kampanye dibatalkan lebih dulu, lalu menarik hadiahnya sebagian demi sebagian, jadi penarikannya bisa
  /// terputus di tengah jalan.
  String _pesanBatal() {
    if (_sibuk) return 'Sedang menarik hadiah dari peringkat...';
    if (_dasar.isNotEmpty) {
      final poin = _dasar.fold<int>(0, (j, h) => j + h.poin);
      return 'Pembatalan belum selesai. ${_dasar.length} penerima (${formatAngka(poin)} poin) masih dihitung di peringkat. Tekan Lanjutkan pembatalan.';
    }
    if (_batalBelumTuntas) return 'Pembatalan belum selesai. Tekan Lanjutkan pembatalan untuk menuntaskannya.';
    return 'Kampanye ini sudah dibatalkan. Hadiahnya tidak lagi dihitung di peringkat.';
  }

  Widget _kepala() {
    final galat = _dicoba ? galatKepala(judul: _judul.text, keterangan: _keterangan.text) : const <String>[];
    final sumber = _sumber;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_dibatalkan) ...[
          Spanduk(nada: Nada.peringatan, pesan: _pesanBatal()),
          const SizedBox(height: Jarak.s3),
        ],
        TextField(
          controller: _judul,
          enabled: !_sibuk && !_dibatalkan,
          maxLength: Kontrak.batasKampanyeJudulMaks,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Judul kampanye',
            helperText: 'Terlihat oleh penerima di riwayat poin. Contoh: Juara Tryout Akbar 1.',
            errorText: galat.where((g) => g.startsWith('Judul')).firstOrNull,
            errorMaxLines: 2,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Jarak.s2),
        TextField(
          controller: _keterangan,
          enabled: !_sibuk && !_dibatalkan,
          minLines: 1,
          maxLines: 4,
          maxLength: Kontrak.batasKampanyeKeteranganMaks,
          decoration: InputDecoration(
            labelText: 'Keterangan untuk panitia (opsional)',
            helperText: 'Tidak terlihat oleh peserta.',
            errorText: galat.where((g) => g.startsWith('Keterangan')).firstOrNull,
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (sumber != null) ...[
          const SizedBox(height: Jarak.s2),
          Wrap(
            spacing: Jarak.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Dari tryout: ${sumber.judulUjian}'),
              if (!_dibatalkan)
                TextButton(onPressed: _sibuk ? null : () => setState(() => _sumber = null), child: const Text('Lepas tryout')),
            ],
          ),
        ],
      ],
    );
  }

  Widget _penerima(List<PendaftarProgram> peserta) {
    final tema = Theme.of(context).textTheme;
    final kini = _barisKini;
    final total = kini.fold<int>(0, (j, b) => j + (b.poin ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Penerima (${kini.length})', style: tema.titleMedium),
        const SizedBox(height: Jarak.s1),
        if (!_dibatalkan || kini.isNotEmpty)
          Text('Total ${formatAngka(total)} poin.${_dibatalkan ? '' : ' Nilai yang diisi adalah poin akhir tiap penerima, bukan tambahan.'}', style: tema.bodySmall),
        const SizedBox(height: Jarak.s2),
        if (!_dibatalkan || _dasar.isNotEmpty)
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              if (!_dibatalkan) ...[
                OutlinedButton.icon(onPressed: _sibuk ? null : () => _tambahPeserta(peserta), icon: const Icon(Icons.person_add_alt), label: const Text('Tambah peserta')),
                OutlinedButton.icon(onPressed: _sibuk ? null : () => _dariTryout(peserta), icon: const Icon(Icons.quiz_outlined), label: const Text('Ambil dari tryout')),
                OutlinedButton.icon(onPressed: _sibuk || kini.isEmpty ? null : _isiSama, icon: const Icon(Icons.format_list_numbered), label: const Text('Isi poin sama')),
              ],
              // Isinya hadiah yang tersimpan, bukan isian di layar: berkas ini catatan siapa yang benar-benar menerima.
              if (_dasar.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: _sibuk ? null : () => unduhCsv(context, ref, 'hadiah-${namaBerkasAman(_kepalaTersimpan?.judul ?? '')}.csv', csvHadiah(_dasar, peserta)),
                  icon: const Icon(Icons.download),
                  label: const Text('Unduh daftar penerima'),
                ),
            ],
          ),
        const SizedBox(height: Jarak.s3),
        if (kini.isEmpty)
          _dibatalkan
              ? const Kosong(ikon: Icons.redeem_outlined, judul: 'Tidak ada penerima lagi', pesan: 'Semua hadiah kampanye ini sudah ditarik.')
              : const Kosong(ikon: Icons.redeem_outlined, judul: 'Belum ada penerima', pesan: 'Tambah peserta satu per satu atau ambil dari peringkat tryout.')
        else
          for (final b in kini) KeyedSubtree(key: _kunciBaris.putIfAbsent(b.uid, GlobalKey.new), child: _barisPenerima(b)),
      ],
    );
  }

  Widget _barisPenerima(BarisPenerima b) {
    final tema = Theme.of(context).textTheme;
    final aktif = !_sibuk && !_dibatalkan;
    return Card(
      key: ValueKey('penerima-${b.uid}'),
      margin: const EdgeInsets.only(bottom: Jarak.s2),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s2, Jarak.s1, Jarak.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.nama, style: tema.titleSmall),
                      if (b.kelas != null) Text('Kelas ${b.kelas}', style: tema.bodySmall),
                    ],
                  ),
                ),
                if (aktif)
                  IconButton(tooltip: 'Keluarkan ${b.nama}', icon: const Icon(Icons.close), onPressed: () => _hapusBaris(b.uid)),
              ],
            ),
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _poin[b.uid],
                    enabled: aktif,
                    keyboardType: TextInputType.number,
                    inputFormatters: formatterAngka,
                    decoration: InputDecoration(labelText: 'Poin', errorText: _dicoba ? galatTeksPoin(_poin[b.uid]?.text ?? '') : null),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 180, maxWidth: 420),
                  child: TextField(
                    controller: _catatan[b.uid],
                    enabled: aktif,
                    maxLength: Kontrak.batasHadiahCatatanMaks,
                    decoration: InputDecoration(
                      labelText: 'Catatan (opsional)',
                      hintText: 'Mis. Peringkat 1',
                      counterText: '',
                      errorText: _dicoba ? galatCatatan(b.catatan) : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Bilah atas yang tetap terlihat: kembali ke daftar, Simpan, dan Batalkan kampanye.
  Widget _bilah() {
    return BilahAksi(
      atas: true,
      maks: _lebarIsi,
      sibuk: _sibuk,
      keterangan: TextButton.icon(onPressed: _sibuk ? null : _kembali, icon: const Icon(Icons.arrow_back), label: const Text('Semua kampanye')),
      aksi: [
        if (!_dibatalkan)
          FilledButton.icon(
            onPressed: _sibuk ? null : _simpan,
            icon: const Icon(Icons.save_outlined),
            label: Text(_sibuk ? 'Menyimpan...' : 'Simpan kampanye'),
          ),
        if (!_baru && (!_dibatalkan || _batalBelumTuntas))
          OutlinedButton.icon(
            onPressed: _sibuk ? null : _batalkan,
            style: OutlinedButton.styleFrom(foregroundColor: Warna.salah),
            icon: const Icon(Icons.block),
            label: Text(_dibatalkan ? 'Lanjutkan pembatalan' : 'Batalkan kampanye'),
          ),
      ],
    );
  }

  /// Hasil simpan terakhir: orang yang dilewati server (lima dulu) dan galat kirim. Di atas isian supaya terlihat tanpa
  /// menggulir, karena tombol Simpan ada di bilah atas.
  List<Widget> _hasilKirim() => [
    if (_dilewati.isNotEmpty) ...[
      Spanduk(
        key: const ValueKey('dilewati'),
        nada: Nada.peringatan,
        umumkan: true,
        judul: '${_dilewati.length} orang dilewati',
        isi: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final d in _semuaDilewati ? _dilewati : _dilewati.take(_dilewatiMaks)) Text('${d.nama}: ${d.alasan}'),
            if (_dilewati.length > _dilewatiMaks)
              TextButton(
                key: const ValueKey('lihat-semua-dilewati'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: Jarak.s2)),
                onPressed: () => setState(() => _semuaDilewati = !_semuaDilewati),
                child: Text(_semuaDilewati ? 'Tampilkan lebih sedikit' : 'Lihat semua (${_dilewati.length})'),
              ),
          ],
        ),
      ),
      const SizedBox(height: Jarak.s3),
    ],
    if (_galatKirim != null) ...[
      Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galatKirim!),
      const SizedBox(height: Jarak.s3),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final pendaftar = ref.watch(pendaftarProgramProvider(widget.programId));
    final hadiah = _baru ? const AsyncData<List<Hadiah>>([]) : ref.watch(hadiahKampanyeProvider(_kunci));
    if (!_baru) {
      // Di sini, bukan sambil membangun: mengganti isi kolom memberi tahu kolom yang sedang tampil.
      ref.listen(hadiahKampanyeProvider(_kunci), (_, baru) {
        final server = baru.value;
        if (_terisi && server != null && !baru.isLoading) setState(() => _ikuti(server));
      });
    }
    // Setelah baris terisi, editor tidak lagi diganti layar memuat (mis. kampanye baru yang baru dibuat mulai dipantau):
    // isian admin tetap di layar, dan hadiah tersimpan dianggap kosong sampai datanya tiba.
    if (!_terisi) {
      if ((pendaftar.isLoading && !pendaftar.hasValue) || (hadiah.isLoading && !hadiah.hasValue)) return const Memuat(pesan: 'Memuat kampanye...');
      final galat = pendaftar.error ?? hadiah.error;
      if (galat != null && (!pendaftar.hasValue || !hadiah.hasValue)) {
        // Bilah atas belum ada, jadi jalan kembali ke daftar ditaruh di bawah pesannya.
        return Center(
          child: SingleChildScrollView(
            child: Column(
              children: [
                PesanGalat(
                  GalatBimbel.dari(galat).pesan,
                  ulangi: () => ref
                    ..invalidate(pendaftarProgramProvider(widget.programId))
                    ..invalidate(hadiahKampanyeProvider(_kunci)),
                ),
                TextButton.icon(onPressed: widget.padaSelesai, icon: const Icon(Icons.arrow_back), label: const Text('Semua kampanye')),
              ],
            ),
          ),
        );
      }
    }
    final peserta = pesertaDiterima(pendaftar.value ?? const []);
    if (!_terisi) {
      _terisi = true;
      _dasar = hadiah.value ?? const [];
      _aturBaris(barisDariHadiah(_dasar, peserta));
    }
    laporBerubah(_perluDisimpan());
    return PopScope(
      canPop: !_sibuk,
      child: IsiBerbilah(
        kepala: _bilah(),
        isi: Padding(
          padding: const EdgeInsets.only(top: Jarak.s4),
          child: Lebar(
            maks: _lebarIsi,
            child: Column(
              key: _kunciAtas,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._hasilKirim(),
                _kepala(),
                const SizedBox(height: Jarak.s4),
                _penerima(peserta),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dialog memilih peserta diterima yang belum menjadi penerima (cari nama, centang banyak).
class _DialogPilihPeserta extends StatefulWidget {
  const _DialogPilihPeserta({required this.calon});

  final List<PendaftarProgram> calon;

  @override
  State<_DialogPilihPeserta> createState() => _DialogPilihPesertaState();
}

class _DialogPilihPesertaState extends State<_DialogPilihPeserta> {
  final TextEditingController _cari = TextEditingController();
  final Set<String> _dipilih = {};

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = _cari.text.trim().toLowerCase();
    final tampil = [for (final p in widget.calon) if (k.isEmpty || p.nama.toLowerCase().contains(k)) p];
    return AlertDialog(
      title: const Text('Tambah peserta'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _cari,
              decoration: const InputDecoration(labelText: 'Cari nama peserta', prefixIcon: Icon(Icons.search)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Jarak.s2),
            if (widget.calon.isEmpty)
              const Text('Semua peserta diterima sudah ada di daftar penerima.')
            else if (tampil.isEmpty)
              const Text('Tidak ada nama yang cocok.')
            else ...[
              if (tampil.length > 100) const Text('Hanya 100 teratas yang ditampilkan. Cari nama untuk menemukan yang lain.'),
              for (final p in tampil.take(100))
                CheckboxListTile(
                  key: ValueKey('pilih-${p.uid}'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _dipilih.contains(p.uid),
                  onChanged: (v) => setState(() => (v ?? false) ? _dipilih.add(p.uid) : _dipilih.remove(p.uid)),
                  title: Text(p.nama),
                  subtitle: p.kelas == null ? null : Text('Kelas ${p.kelas}'),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: _dipilih.isEmpty ? null : () => Navigator.pop(context, [for (final p in widget.calon) if (_dipilih.contains(p.uid)) p]),
          child: Text(_dipilih.isEmpty ? 'Tambah' : 'Tambah ${_dipilih.length}'),
        ),
      ],
    );
  }
}

/// Dialog satu angka: poin yang sama untuk semua penerima.
class _DialogPoinSama extends StatefulWidget {
  const _DialogPoinSama();

  @override
  State<_DialogPoinSama> createState() => _DialogPoinSamaState();
}

class _DialogPoinSamaState extends State<_DialogPoinSama> {
  final TextEditingController _poin = TextEditingController();
  bool _dicoba = false;

  @override
  void dispose() {
    _poin.dispose();
    super.dispose();
  }

  void _pakai() {
    setState(() => _dicoba = true);
    if (galatTeksPoin(_poin.text) == null) Navigator.pop(context, int.parse(_poin.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    constraints: batasDialog,
    scrollable: true,
    title: const Text('Isi poin sama'),
    content: TextField(
      controller: _poin,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: formatterAngka,
      decoration: InputDecoration(
        labelText: 'Poin untuk semua penerima',
        helperText: '1 sampai ${Kontrak.batasHadiahPoinMaks}.',
        errorText: _dicoba ? galatTeksPoin(_poin.text) : null,
      ),
      onSubmitted: (_) => _pakai(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: _pakai, child: const Text('Isi')),
    ],
  );
}
