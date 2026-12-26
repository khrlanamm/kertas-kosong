import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_alumni.dart';
import '../../../data/providers.dart' show authProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_alumni.dart';
import '../../../tema.dart';
import '../../../util/bimbel/saring_alumni.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/bimbel/tautan_wa.dart' show normalEmailAlumni, normalTiktokAlumni;
import '../../../util/bimbel/validasi.dart' show normalNoHp;
import '../../../util/profil.dart' show normalInstagramProfil;
import '../../../util/waktu.dart' show formatTanggal;
import '../../../widget/bimbel/foto_akun.dart' show pilihFotoPersegi;
import '../../../widget/bimbel/panduan_foto.dart';
import '../../../widget/spanduk_tertunda.dart';
import '../../../widget/umum.dart' show IsiDialogBergulir, tunjukkanDiLayar;
import 'avatar_alumni.dart';

/// Buka isian alumni sebagai dialog. [ubah] mengisi ulang data yang sudah ada; null berarti tambah orang baru. [semua] =
/// direktori yang sedang dimuat, sumber saran ejaan kampus, fakultas, jurusan, prodi, dan label. Mengembalikan hasil simpan,
/// atau null bila dibatalkan.
Future<HasilSimpanAlumni?> tampilkanFormAlumni(BuildContext context, {Alumni? ubah, List<Alumni> semua = const []}) => showDialog<HasilSimpanAlumni>(
  context: context,
  barrierDismissible: false,
  builder: (_) => FormAlumni(ubah: ubah, semua: semua),
);

/// Isian satu orang di direktori Konsultasi Jurusan: foto, data kampus, kontak opsional (WhatsApp, email, Instagram, TikTok), label, penanda konselor, dan
/// persetujuan (wajib dicentang saat menambah; saat mengubah hanya ditampilkan tanggalnya).
class FormAlumni extends ConsumerStatefulWidget {
  const FormAlumni({super.key, this.ubah, this.semua = const []});

  /// Data yang diubah; null untuk orang baru.
  final Alumni? ubah;
  final List<Alumni> semua;

  @override
  ConsumerState<FormAlumni> createState() => _FormAlumniState();
}

enum _Isian { nama, kampus, fakultas, jurusan, prodi, noWa, email, instagram, tiktok, label, setuju }

class _FormAlumniState extends ConsumerState<FormAlumni> with LaporIsianDialog {
  late final TextEditingController _nama;
  late final TextEditingController _kampus;
  late final TextEditingController _fakultas;
  late final TextEditingController _jurusan;
  late final TextEditingController _prodi;
  late final TextEditingController _noWa;
  late final TextEditingController _email;
  late final TextEditingController _instagram;
  late final TextEditingController _tiktok;
  late final TextEditingController _label;
  late final List<TextEditingController> _kolom = [_nama, _kampus, _fakultas, _jurusan, _prodi, _noWa, _email, _instagram, _tiktok, _label];

  /// Isi [_kolom] saat dialog dibuka, sesudah dipangkas: spasi di ujung tidak ikut tersimpan.
  late final List<String> _isiAwal;

  /// Jarak di atas tiap isian, tempat dialog menggulir bila isian itu salah.
  final _jangkar = {for (final i in _Isian.values) i: GlobalKey()};

  /// Autocomplete yang diberi pengendali sendiri juga harus diberi fokusnya sendiri.
  final _fokusKampus = FocusNode();
  final _fokusFakultas = FocusNode();
  final _fokusJurusan = FocusNode();
  final _fokusProdi = FocusNode();
  final _fokusLabel = FocusNode();

  late bool _konselor;
  bool _setuju = false;
  PilihanFotoAlumni _foto = const FotoTetap();
  bool _memprosesFoto = false;
  String? _galatFoto;
  bool _sibuk = false;

  /// Simpanannya menunggu koneksi. Formulirnya tetap terkunci ([_sibuk]), tetapi boleh ditutup.
  bool _tertunda = false;
  bool _dicoba = false;
  String? _galat;

  late final List<String> _saranKampus;
  late final List<String> _saranFakultas;
  late final List<String> _saranJurusan;
  late final List<String> _saranProdi;
  late final List<String> _saranLabel;

  Alumni? get _lama => widget.ubah;
  bool get _mengubah => _lama != null;
  bool get _nonaktif => _sibuk || _memprosesFoto;

  /// Ada isian yang hilang bila dialog ditutup. Yang tertunda tidak hilang: terkirim sendiri.
  bool get _berubah {
    if (_tertunda) return false;
    for (final (i, c) in _kolom.indexed) {
      if (c.text.trim() != _isiAwal[i]) return true;
    }
    return _konselor != (_lama?.konselor ?? false) || _setuju || _foto is! FotoTetap;
  }

  void _lapor() => laporIsian(_berubah);

  /// Ganti isian yang bukan teks lewat [ganti], lalu laporkan apakah ada yang belum tersimpan.
  void _ubahIsian(VoidCallback ganti) {
    setState(ganti);
    _lapor();
  }

  @override
  void initState() {
    super.initState();
    final a = _lama;
    _nama = TextEditingController(text: a?.nama ?? '');
    _kampus = TextEditingController(text: a?.kampus ?? '');
    _fakultas = TextEditingController(text: a?.fakultas ?? '');
    _jurusan = TextEditingController(text: a?.jurusan ?? '');
    _prodi = TextEditingController(text: a?.prodi ?? '');
    _noWa = TextEditingController(text: a?.noWa ?? '');
    _email = TextEditingController(text: a?.email ?? '');
    _instagram = TextEditingController(text: a?.instagram ?? '');
    _tiktok = TextEditingController(text: a?.tiktok ?? '');
    _label = TextEditingController(text: a?.label ?? '');
    _konselor = a?.konselor ?? false;
    final semua = widget.semua;
    _saranKampus = pilihanUnik(semua.map((x) => x.kampus));
    _saranFakultas = pilihanUnik(semua.map((x) => x.fakultas));
    _saranJurusan = pilihanUnik(semua.map((x) => x.jurusan));
    _saranProdi = pilihanUnik(semua.map((x) => x.prodi));
    _saranLabel = pilihanUnik(semua.map((x) => x.label));
    _isiAwal = [for (final c in _kolom) c.text.trim()];
    for (final c in _kolom) {
      c.addListener(_lapor);
    }
  }

  @override
  void dispose() {
    for (final c in _kolom) {
      c.dispose();
    }
    for (final f in [_fokusKampus, _fokusFakultas, _fokusJurusan, _fokusProdi, _fokusLabel]) {
      f.dispose();
    }
    super.dispose();
  }

  // -------------------------------------------------------------------------------------------------------------------------
  // Validasi (panjang dihitung sebagai `String.length` sesudah dipangkas, tidak pernah lebih kecil dari hitungan rules)

  static String? _wajib(String v, String nama, int maks) {
    final t = v.trim();
    if (t.isEmpty) return '$nama wajib diisi.';
    if (t.length > maks) return '$nama maksimal $maks karakter.';
    return null;
  }

  static String? _opsional(String v, String nama, int maks) => v.trim().length > maks ? '$nama maksimal $maks karakter.' : null;

  String? get _salahNama => _wajib(_nama.text, 'Nama', Kontrak.batasNamaMaks);
  String? get _salahKampus => _wajib(_kampus.text, 'Kampus', Kontrak.batasAlumniTeksMaks);
  String? get _salahFakultas => _opsional(_fakultas.text, 'Fakultas', Kontrak.batasAlumniTeksMaks);
  String? get _salahJurusan => _wajib(_jurusan.text, 'Jurusan', Kontrak.batasAlumniTeksMaks);
  String? get _salahProdi => _opsional(_prodi.text, 'Program studi', Kontrak.batasAlumniTeksMaks);
  String? get _salahLabel => _opsional(_label.text, 'Label', Kontrak.batasAlumniLabelMaks);

  // Kontak semuanya opsional (A-180): kosong sah, terisi harus berbentuk benar.
  String? get _salahNoWa {
    if (_noWa.text.trim().isEmpty) return null;
    return normalNoHp(_noWa.text) == null ? 'Nomor WhatsApp tidak valid. Contoh: 081234567890.' : null;
  }

  String? get _salahEmail {
    if (_email.text.trim().isEmpty) return null;
    return normalEmailAlumni(_email.text) == null ? 'Email tidak valid. Contoh: nama@contoh.com.' : null;
  }

  String? get _salahInstagram {
    if (_instagram.text.trim().isEmpty) return null;
    return normalInstagramProfil(_instagram.text) == null ? 'Username Instagram tidak valid. Contoh: nama.kamu.' : null;
  }

  String? get _salahTiktok {
    if (_tiktok.text.trim().isEmpty) return null;
    return normalTiktokAlumni(_tiktok.text) == null ? 'Username TikTok tidak valid. Contoh: nama.kamu (2 sampai 24 karakter).' : null;
  }

  static String _atauKosong(String? v) => v ?? '';

  /// Persetujuan wajib saat menambah orang baru; data lama sudah membawa persetujuannya.
  String? get _salahSetuju => _mengubah || _setuju ? null : 'Centang persetujuan ini sebelum menyimpan.';

  /// Yang salah di tiap isian (null: benar), menurut urutannya di dialog.
  Map<_Isian, String?> get _salah => {
    _Isian.nama: _salahNama,
    _Isian.kampus: _salahKampus,
    _Isian.fakultas: _salahFakultas,
    _Isian.jurusan: _salahJurusan,
    _Isian.prodi: _salahProdi,
    _Isian.noWa: _salahNoWa,
    _Isian.email: _salahEmail,
    _Isian.instagram: _salahInstagram,
    _Isian.tiktok: _salahTiktok,
    _Isian.label: _salahLabel,
    _Isian.setuju: _salahSetuju,
  };

  _Isian? get _pertamaSalah => _salah.entries.where((e) => e.value != null).firstOrNull?.key;

  // -------------------------------------------------------------------------------------------------------------------------
  // Foto

  /// Foto yang akan tampil sesudah disimpan.
  bool get _adaFoto => switch (_foto) {
    FotoBaru() => true,
    FotoDihapus() => false,
    FotoTetap() => _lama?.berfoto ?? false,
  };

  Future<void> _pilihFoto() async {
    setState(() => _galatFoto = null);
    try {
      final hasil = await pilihFotoPersegi(
        context,
        ref,
        // Storage menolak berkas 1 MiB ke atas; hasil 1080 px biasanya jauh di bawahnya.
        maksByte: Kontrak.batasAlumniFotoMaksByte - 1,
        pesanBesar: 'Foto masih terlalu besar (maksimal 1 MB) meski sudah diperkecil. Coba foto lain.',
        memproses: (v) {
          if (mounted) setState(() => _memprosesFoto = v);
        },
      );
      if (hasil != null && mounted) _ubahIsian(() => _foto = FotoBaru(hasil.foto.bytes));
    } on FormatException catch (e) {
      if (mounted) setState(() => _galatFoto = e.message);
    } finally {
      if (mounted) setState(() => _memprosesFoto = false);
    }
  }

  void _hapusFoto() => _ubahIsian(() {
    _galatFoto = null;
    // Foto lama ikut dibuang; tanpa foto lama, cukup lupakan foto baru yang belum diunggah.
    _foto = (_lama?.berfoto ?? false) ? const FotoDihapus() : const FotoTetap();
  });

  // -------------------------------------------------------------------------------------------------------------------------
  // Simpan

  Future<void> _simpan() async {
    setState(() {
      _dicoba = true;
      _galat = null;
    });
    if (_pertamaSalah case final i?) {
      // Sesudah tanda salahnya tampil. Fokus tidak ikut pindah, supaya papan ketik ponsel tidak menutup separuh layar.
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(tunjukkanDiLayar(_jangkar[i]?.currentContext)));
      return;
    }
    setState(() => _sibuk = true);
    final uid = (await ref.read(authProvider.future))?.uid;
    if (!mounted) return;
    if (uid == null) {
      setState(() {
        _sibuk = false;
        _galat = 'Silakan masuk terlebih dahulu.';
      });
      return;
    }
    final isi = IsiAlumni(
      nama: _nama.text.trim(),
      kampus: _kampus.text.trim(),
      fakultas: _fakultas.text.trim(),
      jurusan: _jurusan.text.trim(),
      prodi: _prodi.text.trim(),
      noWa: _atauKosong(normalNoHp(_noWa.text)),
      email: _atauKosong(normalEmailAlumni(_email.text)),
      instagram: _atauKosong(normalInstagramProfil(_instagram.text)),
      tiktok: _atauKosong(normalTiktokAlumni(_tiktok.text)),
      label: _label.text.trim(),
      konselor: _konselor,
    );
    try {
      final hasil = await simpanAlumni(
        ref.read(tulisAlumniProvider),
        uid: uid,
        isi: isi,
        foto: _foto,
        lama: _lama,
        tertunda: () {
          if (mounted) _ubahIsian(() => _tertunda = true);
        },
        disampaikan: () => mounted,
      );
      if (mounted) tutupIsian(hasil);
    } catch (e) {
      if (!mounted) return;
      _ubahIsian(() {
        _sibuk = _tertunda = false;
        _galat = GalatBimbel.dari(e).pesan;
      });
    }
  }

  /// Batal dan tombol mundur: isian yang belum tersimpan ditanyakan dulu.
  Future<void> _batal() async {
    if (_berubah && !await tanyaBuangIsian()) return;
    if (mounted) tutupIsian();
  }

  // -------------------------------------------------------------------------------------------------------------------------
  // Tampilan

  /// Saran ejaan yang sudah dipakai di direktori: cocok bila memuat ketikan (huruf besar-kecil dan spasi berlebih diabaikan).
  /// Ejaan yang persis sama dengan ketikan tidak ditawarkan lagi.
  static Iterable<String> _saran(List<String> pilihan, TextEditingValue v) {
    final q = normalAlumni(v.text);
    if (q.isEmpty) return const [];
    final ketikan = v.text.trim();
    return pilihan.where((p) => p != ketikan && normalAlumni(p).contains(q)).take(8);
  }

  InputDecoration _hiasan(String label, {String? salah, String? bantuan, bool sembunyikanHitungan = true}) => InputDecoration(
    labelText: label,
    errorText: _dicoba ? salah : null,
    errorMaxLines: 3,
    helperText: bantuan,
    helperMaxLines: 3,
    // Batas 150 karakter jarang tersentuh; penghitung hanya untuk kolom pendek supaya dialog tidak ramai.
    counterText: sembunyikanHitungan ? '' : null,
  );

  Widget _kolomSaran({
    required String label,
    required TextEditingController pengendali,
    required FocusNode fokus,
    required List<String> pilihan,
    required int maks,
    String? salah,
    String? bantuan,
    bool sembunyikanHitungan = true,
  }) => Autocomplete<String>(
    textEditingController: pengendali,
    focusNode: fokus,
    // Tanpa saran selama pembaca layar menyala: di web, daftar saran yang terbuka melepas fokus kolomnya, jadi hanya huruf pertama
    // yang masuk.
    optionsBuilder: (v) => SemanticsBinding.instance.semanticsEnabled ? const [] : _saran(pilihan, v),
    onSelected: (_) => setState(() {}),
    fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) => TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: !_nonaktif,
      maxLength: maks,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      decoration: _hiasan(label, salah: salah, bantuan: bantuan, sembunyikanHitungan: sembunyikanHitungan),
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => onFieldSubmitted(),
    ),
  );

  Widget _bagianFoto(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final foto = _foto;
    final Widget pratinjau = switch (foto) {
      FotoBaru(:final data) => ClipOval(
        child: Image.memory(
          data,
          key: const ValueKey('pratinjau-foto-alumni'),
          width: 72,
          height: 72,
          fit: BoxFit.cover,
          semanticLabel: 'Pratinjau foto baru',
          errorBuilder: (context, error, stack) => AvatarAlumni(nama: _nama.text, ukuran: 72),
        ),
      ),
      FotoDihapus() => AvatarAlumni(nama: _nama.text, ukuran: 72),
      FotoTetap() => AvatarAlumni(nama: _nama.text, fotoUrl: _adaFoto ? _lama?.fotoUrl : null, ukuran: 72),
    };
    final keterangan = switch (foto) {
      FotoBaru(:final Uint8List data) => 'Foto baru siap diunggah (${(data.length / 1024).ceil()} KB).',
      FotoDihapus() => 'Foto akan dihapus saat disimpan.',
      FotoTetap() => _adaFoto ? 'Foto tersimpan.' : 'Belum ada foto. Tanpa foto, inisial nama yang tampil.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            pratinjau,
            const SizedBox(width: Jarak.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Foto (tidak wajib)', style: tema.titleSmall),
                  const SizedBox(height: 2),
                  Text(keterangan, style: tema.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        const PoinPanduanFoto(),
        const SizedBox(height: Jarak.s1),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('tombol-pilih-foto-alumni'),
              onPressed: _nonaktif ? null : _pilihFoto,
              icon: _memprosesFoto
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_memprosesFoto ? 'Memproses foto' : (_adaFoto ? 'Ganti foto' : 'Pilih foto')),
            ),
            if (_adaFoto) TextButton(onPressed: _nonaktif ? null : _hapusFoto, child: const Text('Hapus foto')),
          ],
        ),
        if (_galatFoto != null)
          Padding(
            padding: const EdgeInsets.only(top: Jarak.s2),
            child: Text(
              _galatFoto!,
              key: const ValueKey('galat-foto-alumni'),
              style: tema.bodySmall?.copyWith(color: Warna.salah),
            ),
          ),
      ],
    );
  }

  Widget _persetujuan(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final lama = _lama;
    if (lama != null) {
      final waktu = lama.setuju;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.verified_user_outlined, size: 20, color: Warna.benar),
          ),
          const SizedBox(width: Jarak.s2),
          Expanded(
            child: Text(
              waktu == null ? 'Persetujuan dicatat saat data ini ditambahkan.' : 'Persetujuan dicatat ${formatTanggal(waktu)}.',
              style: tema.bodyMedium,
            ),
          ),
        ],
      );
    }
    final salah = _dicoba ? _salahSetuju : null;
    return CheckboxListTile(
      value: _setuju,
      onChanged: _nonaktif ? null : (v) => _ubahIsian(() => _setuju = v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      isError: salah != null,
      title: const Text('Orang ini sudah setuju foto, data, dan kontaknya ditampilkan ke anggota bimbel dan peserta seminar.'),
      subtitle: salah == null ? null : Text(salah, style: tema.bodySmall?.copyWith(color: Warna.salah)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tertunda || (!_berubah && !_sibuk),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_sibuk) unawaited(_batal());
      },
      child: AlertDialog(
        insetPadding: const EdgeInsets.all(Jarak.s4),
        title: Text(_mengubah ? 'Ubah data alumni' : 'Tambah alumni'),
        content: IsiDialogBergulir(
          lebar: 520,
          galat: _dicoba && _pertamaSalah != null ? 'Periksa lagi isian yang ditandai.' : _galat,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _bagianFoto(context),
              SizedBox(key: _jangkar[_Isian.nama], height: Jarak.s4),
              TextField(
                controller: _nama,
                enabled: !_nonaktif,
                maxLength: Kontrak.batasNamaMaks,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: _hiasan('Nama', salah: _salahNama),
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(key: _jangkar[_Isian.kampus], height: Jarak.s2),
              _kolomSaran(
                label: 'Kampus',
                pengendali: _kampus,
                fokus: _fokusKampus,
                pilihan: _saranKampus,
                maks: Kontrak.batasAlumniTeksMaks,
                salah: _salahKampus,
                bantuan: 'Tulis nama lengkapnya, misalnya Institut Teknologi Bandung.',
              ),
              SizedBox(key: _jangkar[_Isian.fakultas], height: Jarak.s2),
              _kolomSaran(
                label: 'Fakultas (tidak wajib)',
                pengendali: _fakultas,
                fokus: _fokusFakultas,
                pilihan: _saranFakultas,
                maks: Kontrak.batasAlumniTeksMaks,
                salah: _salahFakultas,
              ),
              SizedBox(key: _jangkar[_Isian.jurusan], height: Jarak.s2),
              _kolomSaran(
                label: 'Jurusan',
                pengendali: _jurusan,
                fokus: _fokusJurusan,
                pilihan: _saranJurusan,
                maks: Kontrak.batasAlumniTeksMaks,
                salah: _salahJurusan,
              ),
              SizedBox(key: _jangkar[_Isian.prodi], height: Jarak.s2),
              _kolomSaran(
                label: 'Program studi (tidak wajib)',
                pengendali: _prodi,
                fokus: _fokusProdi,
                pilihan: _saranProdi,
                maks: Kontrak.batasAlumniTeksMaks,
                salah: _salahProdi,
              ),
              const SizedBox(height: Jarak.s4),
              Text('Kontak (tidak wajib)', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 2),
              Text('Isi kontak yang bersedia dibagikan. Tiap kontak yang terisi menjadi tombol di kartu alumni.', style: Theme.of(context).textTheme.bodySmall),
              SizedBox(key: _jangkar[_Isian.noWa], height: Jarak.s2),
              TextField(
                key: const ValueKey('kolom-wa-alumni'),
                controller: _noWa,
                enabled: !_nonaktif,
                keyboardType: TextInputType.phone,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: _hiasan('Nomor WhatsApp', salah: _salahNoWa, bantuan: 'Contoh: 081234567890.'),
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(key: _jangkar[_Isian.email], height: Jarak.s2),
              TextField(
                key: const ValueKey('kolom-email-alumni'),
                controller: _email,
                enabled: !_nonaktif,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: _hiasan('Email', salah: _salahEmail),
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(key: _jangkar[_Isian.instagram], height: Jarak.s2),
              TextField(
                key: const ValueKey('kolom-instagram-alumni'),
                controller: _instagram,
                enabled: !_nonaktif,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: _hiasan('Username Instagram', salah: _salahInstagram, bantuan: 'Tanpa @, atau tempel tautan profilnya.'),
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(key: _jangkar[_Isian.tiktok], height: Jarak.s2),
              TextField(
                key: const ValueKey('kolom-tiktok-alumni'),
                controller: _tiktok,
                enabled: !_nonaktif,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: _hiasan('Username TikTok', salah: _salahTiktok, bantuan: 'Tanpa @, atau tempel tautan profilnya.'),
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(key: _jangkar[_Isian.label], height: Jarak.s2),
              _kolomSaran(
                label: 'Label (tidak wajib)',
                pengendali: _label,
                fokus: _fokusLabel,
                pilihan: _saranLabel,
                maks: Kontrak.batasAlumniLabelMaks,
                salah: _salahLabel,
                bantuan: 'Contoh: Alumni Bimbel Ayo Kuliah 2024',
                sembunyikanHitungan: false,
              ),
              const SizedBox(height: Jarak.s2),
              SwitchListTile(
                value: _konselor,
                onChanged: _nonaktif ? null : (v) => _ubahIsian(() => _konselor = v),
                contentPadding: EdgeInsets.zero,
                title: const Text('Konselor jurusan'),
                subtitle: const Text('Tampil di bagian atas halaman Konsultasi Jurusan.'),
              ),
              SizedBox(key: _jangkar[_Isian.setuju], height: Jarak.s2),
              _persetujuan(context),
              if (_tertunda) ...[
                const SizedBox(height: Jarak.s3),
                const SpandukTertunda('Data ini'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _sibuk && !_tertunda ? null : _batal, child: Text(_tertunda ? 'Tutup' : 'Batal')),
          FilledButton(onPressed: _nonaktif ? null : _simpan, child: Text(_sibuk ? 'Menyimpan' : (_mengubah ? 'Simpan perubahan' : 'Simpan'))),
        ],
      ),
    );
  }
}
