import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart' show Keanggotaan;
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import '../../../data/model.dart' show Pendaftar, StatusPendaftar;
import '../../../data/providers.dart' show AkunIni, authProvider, penggunaProvider;
import '../../../layanan/batas_tulis.dart' show batasTulis;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/titipan_token_absen.dart';
import '../../../util/bimbel/validasi.dart';
import '../../../util/peramban.dart' show adalahBrowserDalamAplikasi;
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show pilihanProgramAdminProvider;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../daftar/form/penyedia_daftar.dart' show pendaftarSayaProvider, programTakTerbaca, seminarAbsenDibuka;
import 'panel_absen.dart';
import 'provider_peserta.dart';

/// Berapa kali kiriman otomatis diulang bila galatnya sementara (setelah percobaan pertama).
const int maksUlangAbsen = 3;

/// Galat sementara yang boleh diulang otomatis pada jalur token: jaringan putus (`unavailable`, `deadline-exceeded`) dan
/// transaksi yang dibatalkan Firestore karena beban (`aborted`, hasil sah saat banyak peserta memindai bersamaan). Kiriman
/// token idempoten (`sudahAbsen`) dan transaksi yang dibatalkan tidak menulis apa pun, jadi aman diulang. Galat kontrak
/// tidak pernah diulang.
bool galatJaringan(GalatBimbel g) => g.kode == 'unavailable' || g.kode == 'deadline-exceeded' || g.kode == 'aborted';

const GalatBimbel _kodeTidakValid = GalatBimbel(kode: 'invalid-argument', pesan: 'Kode tidak valid atau sudah kedaluwarsa.', alasan: AlasanAbsen.kodeTidakValid);

/// Kunci sementara bila server tidak menyebut sisa waktunya.
const Duration kunciBawaan = Duration(minutes: 5);

final RegExp _polaIdProgram = RegExp(Kontrak.polaIdDokumenAman);
final RegExp _polaIdPertemuan = RegExp(Kontrak.polaIdPertemuan);
final RegExp _polaToken = RegExp(Kontrak.polaToken);

bool _sah(String? v, RegExp pola) => v != null && pola.hasMatch(v);

String _labelPertemuan(ProgramBimbel? program, String id) {
  final urai = Pertemuan.uraiId(id);
  if (urai == null) return 'Pertemuan';
  final mapel = program?.namaMapel(urai.mapel) ?? urai.mapel.toUpperCase();
  return '$mapel, Fase ${urai.fase}, Kelas ${urai.kelas}';
}

/// Halaman absen (`/absen?p&s&k`). Bila p, s, dan k ada dan pengguna sudah masuk, absen dikirim OTOMATIS satu kali
/// (percobaan ulang 3x untuk galat sementara; "sudah absen" dianggap sukses). Tanpa k, peserta mengetik kode 6 digit
/// dengan pertemuan dari parameter s atau dipilih dari absen yang sedang dibuka. Token tidak pernah ditampilkan,
/// dicatat, atau disimpan: begitu terbaca ke memori, alamat diganti menjadi `/absen?p&s` tanpa k (juga di riwayat peramban).
///
/// Absen seminar memakai alamat tanpa s (`/absen?p&k` dari QR, `/absen?p` untuk kode 6 digit). Jenis program baru
/// diketahui setelah dokumennya terbaca: token tanpa s untuk program bimbel diperlakukan seperti kode yang tidak valid.
/// Akun yang belum terdaftar bisa **Daftar di tempat** selama absen dibuka; token QR-nya dititipkan dan dicoba sekali
/// lagi saat formulir kembali ke halaman ini, dan bila kodenya sudah berganti peserta diminta mengetik kode 6 digit.
/// Tanpa p, halaman juga menampilkan seminar yang absennya sedang dibuka.
class HalamanAbsen extends ConsumerStatefulWidget {
  const HalamanAbsen({super.key, this.programId, this.pertemuanId, this.token});

  final String? programId;
  final String? pertemuanId;
  final String? token;

  @override
  ConsumerState<HalamanAbsen> createState() => _HalamanAbsenState();
}

class _HalamanAbsenState extends ConsumerState<HalamanAbsen> {
  final _kontrolKode = TextEditingController();
  final _kunciForm = GlobalKey<FormState>();
  ProviderSubscription<AsyncValue<Object?>>? _langgananAuth;

  bool _mengirim = false;
  bool _memeriksaJenis = false;
  bool _otomatisMulai = false;

  /// Token ini dititipkan sebelum daftar di tempat: bila ditolak karena kodenya sudah berganti, langsung ke formulir kode.
  bool _setelahDaftar = false;

  /// Pesan di atas formulir kode, mis. setelah daftar di tempat kode QR tadi sudah berganti.
  String? _infoForm;
  late bool _modeForm;
  int _ulangKe = 0;
  HasilAbsen? _hasil;
  GalatBimbel? _galat;
  bool _galatDariToken = false;
  DateTime? _terkunciSampai;
  String? _pertemuanDipilih;

  /// Token QR di memori, dipakai untuk kirim dan kirim ulang. Dibaca dari alamat (`k`) atau, bila alamat sudah diganti
  /// tanpa `k` dan halaman dibangun ulang, dari titipan ([titipanTokenAbsenProvider]).
  String? _token;

  /// Alamat sudah diminta berganti tanpa `k` dan halaman ini menunggu hasilnya: dibangun ulang (halaman baru mengambil token
  /// dari titipan lalu mengirim), atau bila rute tidak memberi kunci dari alamat penuh, tetap hidup dan lanjut di
  /// [didUpdateWidget].
  bool _menungguGantiAlamat = false;

  // Terakhir dihitung saat membangun; dipakai kiriman formulir.
  String? _programIdEfektif;
  String? _pertemuanIdEfektif;
  bool _seminarEfektif = false;
  bool _admin = false;

  bool get _adaToken => (_token ?? '').isNotEmpty;
  bool get _tokenDiAlamat => (widget.token ?? '').isNotEmpty;

  /// Parameter s; null bila tidak ada atau kosong (absen seminar).
  String? get _sid => (widget.pertemuanId ?? '').isEmpty ? null : widget.pertemuanId;
  bool get _pidSah => _sah(widget.programId, _polaIdProgram);
  bool get _tujuanSah => _pidSah && (_sid == null || _sah(_sid, _polaIdPertemuan));
  bool get _bisaOtomatis => _adaToken && _tujuanSah && _sah(_token, _polaToken);

  @override
  void initState() {
    super.initState();
    final titipan = _tokenDiAlamat ? null : ref.read(titipanTokenAbsenProvider).ambilLengkap(widget.programId, _sid);
    _token = _tokenDiAlamat ? widget.token : titipan?.token;
    _setelahDaftar = titipan?.setelahDaftar ?? false;
    _modeForm = !_adaToken;
    if (_adaToken && !_bisaOtomatis) {
      // Tautan rusak atau terpotong: perlakukan seperti kode kedaluwarsa, jangan mengirim apa pun.
      _galat = _kodeTidakValid;
      _galatDariToken = true;
    }
    _pertemuanDipilih = _sah(widget.pertemuanId, _polaIdPertemuan) ? widget.pertemuanId : null;
    _langgananAuth = ref.listenManual<AsyncValue<Object?>>(authProvider, (_, baru) => _cobaMulaiOtomatis(baru.value), fireImmediately: true);
  }

  @override
  void didUpdateWidget(HalamanAbsen lama) {
    super.didUpdateWidget(lama);
    if (_menungguGantiAlamat && !_tokenDiAlamat) {
      // Alamat sudah tanpa `k` dan halaman ini tetap hidup (rute tanpa kunci alamat): lanjutkan dengan token di memori.
      _menungguGantiAlamat = false;
      ref.read(titipanTokenAbsenProvider).bersihkan();
      scheduleMicrotask(() {
        if (mounted) _kirimToken();
      });
    }
  }

  @override
  void dispose() {
    _langgananAuth?.close();
    _kontrolKode.dispose();
    super.dispose();
  }

  /// Kirim otomatis satu kali, hanya setelah pengguna masuk. Selama token masih ada di alamat, alamat diganti dulu
  /// (lihat [_gantiAlamatTanpaToken]); pengiriman dilakukan halaman yang menggantikannya.
  void _cobaMulaiOtomatis(Object? pengguna) {
    if (_otomatisMulai || pengguna == null || !_bisaOtomatis) return;
    _otomatisMulai = true;
    scheduleMicrotask(() {
      if (!mounted) return;
      if (_tokenDiAlamat) {
        _gantiAlamatTanpaToken();
      } else {
        _kirimToken();
      }
    });
  }

  /// Token QR tidak boleh tinggal di bilah alamat dan riwayat peramban: titipkan ke memori lalu ganti alamat menjadi
  /// `/absen?p&s` tanpa `k`. `Router.neglect` membuat alamat lama diganti, bukan ditambah satu entri riwayat lagi.
  void _gantiAlamatTanpaToken() {
    final pid = widget.programId!;
    final sid = _sid;
    final titipan = ref.read(titipanTokenAbsenProvider)..titip(programId: pid, pertemuanId: sid, token: _token!);
    _menungguGantiAlamat = true;
    try {
      Router.neglect(context, () => context.replace(Rute.absen(programId: pid, pertemuanId: sid)));
    } catch (_) {
      // Tanpa router di atas halaman ini: kirim di tempat, token terpaksa tetap di alamat.
      _menungguGantiAlamat = false;
      titipan.bersihkan();
      _kirimToken();
    }
  }

  void _kirimToken() {
    final sid = _sid;
    if (sid != null) {
      unawaited(_kirim(programId: widget.programId!, pertemuanId: sid, token: _token));
    } else {
      unawaited(_kirimTokenTanpaPertemuan());
    }
  }

  /// Token tanpa s hanya sah untuk seminar. Tunggu dokumen program untuk tahu jenisnya; program bimbel atau yang tidak
  /// ditemukan diperlakukan seperti kode yang tidak valid, tanpa memanggil server (percobaan salah dihitung server). Dokumen
  /// yang tidak datang dalam [batasTulis] menjadi galat koneksi, supaya layarnya tidak berhenti di "Mengirim absenmu".
  Future<void> _kirimTokenTanpaPertemuan() async {
    if (_mengirim || _memeriksaJenis) return;
    final pid = widget.programId!;
    setState(() {
      _memeriksaJenis = true;
      _galat = null;
    });
    final galat = await _periksaSeminar(pid);
    if (!mounted) return;
    setState(() {
      _memeriksaJenis = false;
      if (galat != null) {
        _galat = galat;
        _galatDariToken = true;
      }
    });
    if (galat != null) return;
    await _kirim(programId: pid, pertemuanId: null, token: _token);
  }

  /// null bila program [pid] sebuah seminar; selain itu galat yang ditampilkan. Dipisah supaya galatnya tidak diisi dari dalam
  /// `catch` ke variabel yang juga dipakai closure `setState`: dart2js salah mengompilasi bentuk itu, dan pindai QR seminar
  /// selalu ditolak di peramban walau tesnya lulus (lihat tool/periksa-kompilasi.mjs).
  Future<GalatBimbel?> _periksaSeminar(String pid) async {
    try {
      final program = await ref.read(programBimbelProvider(pid).future).timeout(batasTulis);
      return program != null && !program.bimbel ? null : _kodeTidakValid;
    } catch (e) {
      return programTakTerbaca(e) ? _kodeTidakValid : GalatBimbel.dari(e);
    }
  }

  /// Baca lagi dokumen program yang tadi gagal dimuat; tanpa ini Coba lagi hanya mengulang galat yang tersimpan.
  void _bacaUlangProgram() {
    if (!_pidSah) return;
    final program = programBimbelProvider(widget.programId!);
    if (ref.read(program).hasError) ref.invalidate(program);
  }

  /// Satu kiriman ([pertemuanId] null: absen seminar). Tombol dan kirim ulang manual tidak menggandakan karena
  /// [_mengirim] diperiksa dan diset sebelum await.
  Future<void> _kirim({required String programId, required String? pertemuanId, String? token, String? kode}) async {
    if (_mengirim) return;
    // Token titipan dari sebelum daftar di tempat hanya dicoba sekali.
    final setelahDaftar = _setelahDaftar && token != null;
    _setelahDaftar = false;
    setState(() {
      _mengirim = true;
      _galat = null;
      _ulangKe = 0;
    });
    final fungsi = ref.read(fungsiBimbelProvider);
    try {
      final HasilAbsen hasil;
      if (token != null) {
        hasil = await _denganUlang(() => fungsi.absen(programId: programId, pertemuanId: pertemuanId, token: token));
      } else {
        // Kode 6 digit tidak diulang otomatis: tebakan yang salah dihitung server, jadi biarkan peserta menekan Kirim lagi.
        hasil = await fungsi.absen(programId: programId, pertemuanId: pertemuanId, kode: kode);
      }
      if (!mounted) return;
      // Poinnya berubah: beranda membaca lagi posisinya, bukan memakai daftar yang masih disimpan.
      ref.invalidate(peringkatPesertaProvider(programId));
      setState(() {
        _hasil = hasil;
        _mengirim = false;
        _terkunciSampai = null;
      });
    } catch (e) {
      final g = GalatBimbel.dari(e);
      if (!mounted) return;
      if (setelahDaftar && g.alasan == AlasanAbsen.kodeTidakValid) {
        // Selama mengisi formulir pendaftaran, kode di layar sudah berganti: minta kode 6 digit yang sedang tampil.
        setState(() {
          _mengirim = false;
          _modeForm = true;
          _galat = null;
          _infoForm = 'Kode QR tadi sudah berganti. Ketik kode 6 digit yang tampil di layar panitia.';
        });
        return;
      }
      setState(() {
        _galat = g;
        _galatDariToken = token != null;
        _mengirim = false;
        _terkunciSampai = g.alasan == AlasanAbsen.terkunci ? ref.read(jamServerProvider).sekarang().add(g.sisaDetik == null ? kunciBawaan : Duration(seconds: g.sisaDetik!)) : null;
      });
    }
  }

  /// Ulangi [kirim] untuk galat sementara ([galatJaringan]) sampai [maksUlangAbsen] kali, dengan jeda singkat yang membesar.
  Future<HasilAbsen> _denganUlang(Future<HasilAbsen> Function() kirim) async {
    final jeda = ref.read(jedaUlangAbsenProvider);
    for (var ke = 0;; ke++) {
      try {
        return await kirim();
      } catch (e) {
        final g = GalatBimbel.dari(e);
        if (!galatJaringan(g) || ke >= maksUlangAbsen || !mounted) rethrow;
        setState(() => _ulangKe = ke + 1);
        await Future<void>.delayed(jeda(ke + 1));
        // Halaman ditinggalkan selama jeda: jangan mengirim lagi. Kiriman yang tak terlihat pengguna bisa mencatat poin tanpa
        // konfirmasi, atau dihitung server sebagai percobaan salah (kunci sementara) bila tokennya sudah berganti.
        if (!mounted) rethrow;
      }
    }
  }

  void _kirimUlangToken() {
    if (!_bisaOtomatis) return;
    _bacaUlangProgram();
    _kirimToken();
  }

  void _bukaForm() {
    _bacaUlangProgram();
    setState(() {
      _modeForm = true;
      _galat = null;
      _terkunciSampai = null;
    });
  }

  Future<void> _kirimForm() async {
    if (_mengirim) return;
    if (!(_kunciForm.currentState?.validate() ?? false)) return;
    final pid = _programIdEfektif;
    final seminar = _seminarEfektif;
    final sid = seminar ? null : _pertemuanIdEfektif;
    if (pid == null || (sid == null && !seminar)) {
      tampilkanPesan(context, 'Pilih pertemuan yang absennya sedang dibuka.', galat: true);
      return;
    }
    setState(() => _infoForm = null);
    await _kirim(programId: pid, pertemuanId: sid, kode: normalKodeEnamDigit(_kontrolKode.text));
  }

  /// Tombol **Daftar di tempat** untuk galat `belumDaftar`: hanya untuk seminar yang absennya sedang dibuka.
  VoidCallback? _aksiDaftar(ProgramBimbel? program) {
    if (!_seminarEfektif || program == null || !program.terbit) return null;
    if (!program.absenSeminarTerbukaPada(ref.read(jamServerProvider).sekarang())) return null;
    return () => _daftarDiTempat(program.id);
  }

  /// Tombol **Buka langkah Absen** untuk admin yang ditolak di seminar asli yang sedang terbit: server hanya menerima peserta di sana,
  /// dan jawabannya sama dengan jawaban untuk program yang tidak aktif.
  VoidCallback? _aksiLangkahAbsen(ProgramBimbel? program) {
    if (!_admin || !_seminarEfektif || program == null || !program.terbit || program.uji) return null;
    return () => context.go(Rute.adminProgramEditor(program.id, langkah: 'absen'));
  }

  /// Pindah ke formulir pendaftaran seminar, lalu kembali ke `/absen?p`. Token QR yang ditolak dititipkan supaya dicoba
  /// sekali lagi sesudahnya. Memakai `go` (bukan `push`): halaman absen yang baru dibangun dari awal dan mengambil titipan.
  void _daftarDiTempat(String pid) {
    final token = _token;
    if (_galatDariToken && token != null && _sah(token, _polaToken)) {
      ref.read(titipanTokenAbsenProvider).titip(programId: pid, token: token, setelahDaftar: true);
    }
    context.go(Rute.formDaftar(pid, PeranProgram.peserta, ke: Rute.absen(programId: pid)));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final dalamAplikasi = adalahBrowserDalamAplikasi(ref.watch(agenPenggunaProvider));
    // Program dari parameter p; bila tidak ada, dari keanggotaan (tidak menunggu program selesai dimuat).
    final anggota = ref.watch(keanggotaanSayaProvider);
    final keanggotaan = anggota.value;
    final pid = _pidSah ? widget.programId : (keanggotaan?.programId.isNotEmpty ?? false) ? keanggotaan!.programId : null;
    final anggotaMemuat = pid == null && anggota.isLoading;
    _programIdEfektif = pid;
    final programAsync = pid == null ? null : ref.watch(programBimbelProvider(pid));
    final program = programAsync?.value;
    // p dari alamat tanpa s: seminar atau bimbel, baru diketahui dari dokumen program.
    final cekJenis = _pidSah && _sid == null;
    _seminarEfektif = cekJenis && program != null && !program.bimbel;
    _admin = ref.watch(penggunaProvider).value?.admin ?? false;
    // Rules menolak membaca program yang tidak ada, jadi penolakan itu berarti "tidak ditemukan", bukan galat yang bisa diulang.
    final tidakAda =
        _pidSah && program == null && programAsync != null && (programAsync.hasValue || (programAsync.hasError && programTakTerbaca(programAsync.error!)));

    final Widget isi = auth.when(
      loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: 'Memeriksa akunmu')),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(authProvider)),
      data: (user) => user == null ? _perluMasuk() : _konten(pid, cekJenis ? programAsync : null, program, keanggotaan, anggotaMemuat, tidakAda: tidakAda),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Absen'),
        // Peserta tiba dari kamera ponsel di tab baru: tidak ada riwayat untuk tombol kembali, jadi beri jalan pulang ke beranda.
        leading: context.canPop()
            ? null
            : IconButton(tooltip: 'Ke beranda', icon: const Icon(Icons.home_outlined), onPressed: () => context.go(Rute.beranda)),
        actions: const [MenuAkun()],
      ),
      body: ListView(
        children: [
          Lebar(
            maks: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dalamAplikasi && _hasil == null) const PeringatanBrowser(),
                isi,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _perluMasuk() => Kosong(
    ikon: Icons.lock_outline,
    judul: 'Masuk dulu untuk absen',
    pesan: 'Absen dicatat atas nama akunmu. Masuk, lalu halaman ini akan membuka absenmu.',
    aksi: FilledButton(
      onPressed: () => context.go(Rute.masuk(ke: Rute.absen(programId: widget.programId, pertemuanId: widget.pertemuanId, token: _token))),
      child: const Text('Masuk'),
    ),
  );

  /// [jenis] = dokumen program bila jenisnya (seminar atau bimbel) menentukan formulir: p dari alamat tanpa s. [tidakAda]: program di
  /// alamatnya tidak ada.
  Widget _konten(String? pid, AsyncValue<ProgramBimbel?>? jenis, ProgramBimbel? program, Keanggotaan? anggota, bool anggotaMemuat, {required bool tidakAda}) {
    final hasil = _hasil;
    if (hasil != null) {
      if (hasil.seminar || _seminarEfektif) return PanelBerhasilAbsenSeminar(hasil: hasil, programId: pid ?? '', judul: program?.judul);
      final sid = _pertemuanIdEfektif ?? widget.pertemuanId;
      return PanelBerhasilAbsen(
        hasil: hasil,
        pertemuan: sid != null && _sah(sid, _polaIdPertemuan) ? _labelPertemuan(program, sid) : null,
        // Admin tanpa keanggotaan melihat peringkat program yang dipilihnya: pilihkan program yang barusan diabsen.
        padaPeringkat: pid == null
            ? null
            : () {
                ref.read(pilihanProgramAdminProvider.notifier).pilih(pid);
                context.go(Rute.peringkat);
              },
      );
    }
    // Kiriman lewat QR selalu berjalan dulu, dan kiriman yang sedang berjalan berakhir dengan jawabannya sendiri.
    if (_seminarEfektif && !_mengirim && !_memeriksaJenis && (_modeForm || _galat != null)) {
      final saya = ref.watch(pendaftarSayaProvider(pid!)).akunIni.value;
      final hadir = saya?.hadir;
      if (hadir != null && saya!.status == StatusPendaftar.diterima) {
        return PanelBerhasilAbsenSeminar(
          hasil: HasilAbsen(status: StatusAbsen.sudahAbsen, waktuMs: hadir.waktu.millisecondsSinceEpoch, seminar: true),
          programId: pid,
          judul: program?.judul,
        );
      }
      if (program?.status == StatusProgram.selesai) {
        return Kosong(
          ikon: Icons.flag_outlined,
          judul: 'Seminar ini sudah selesai',
          pesan: 'Absen tidak dibuka lagi. Bila kamu hadir tetapi belum tercatat, hubungi panitia.',
          aksi: FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
        );
      }
    }
    final galat = _galatTampil(pid, anggota);
    // Absen kelas lewat QR dikirim tanpa menunggu dokumen programnya; untuk program yang tidak ada server menjawab "tidak aktif".
    if (!_modeForm && !(tidakAda && galat?.alasan == AlasanAbsen.programTidakAktif)) return _kirimOtomatis(program, galat);
    if (anggotaMemuat) return const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: 'Memeriksa keanggotaanmu'));
    if (tidakAda) {
      return Kosong(
        ikon: Icons.search_off,
        judul: 'Program tidak ditemukan',
        pesan: 'Tautan absen ini mungkin salah atau programnya sudah dihapus.',
        aksi: FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
      );
    }
    if (jenis != null && !jenis.hasValue) {
      if (jenis.hasError) {
        return PesanGalat(GalatBimbel.dari(jenis.error!).pesan, ulangi: () => ref.invalidate(programBimbelProvider(pid!)));
      }
      return const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: 'Memuat program'));
    }
    final belumBisa = _belumBisaAbsen(pid, anggota);
    final form = belumBisa == null
        ? _formKode(pid, program, anggota)
        : PanelGalatAbsen(galat: GalatBimbel(kode: 'permission-denied', pesan: belumBisa.pesan, alasan: belumBisa), dariToken: false, dalamForm: false, mengirim: false);
    // Anggota bimbel tanpa p: seminar yang absennya dibuka tampil di bawah formulir pertemuan.
    if (widget.programId == null && pid != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [form, const _DaftarSeminarTerbuka(kartu: true)]);
    }
    return form;
  }

  /// Alasan akun ini pasti ditolak absen kelas di program [pid] menurut keanggotaannya sendiri; null bila boleh, belum diketahui,
  /// atau server yang memutuskan (tanpa keanggotaan, program lain, dan admin, yang boleh absen di program uji).
  AlasanAbsen? _belumBisaAbsen(String? pid, Keanggotaan? anggota) {
    if (pid == null || anggota == null || anggota.programId != pid || _seminarEfektif || _admin) return null;
    if (anggota.peran != PeranProgram.peserta) return AlasanAbsen.bukanPeserta;
    return anggota.status == StatusPendaftar.menunggu ? AlasanAbsen.belumDiterima : null;
  }

  /// [_galat] untuk ditampilkan. Server menjawab `bukanAnggota` juga untuk pendaftar yang masih menunggu; keanggotaannya sendiri
  /// menyebut sebabnya.
  GalatBimbel? _galatTampil(String? pid, Keanggotaan? anggota) {
    final g = _galat;
    if (g == null || g.alasan != AlasanAbsen.bukanAnggota || _belumBisaAbsen(pid, anggota) != AlasanAbsen.belumDiterima) return g;
    return GalatBimbel(kode: g.kode, pesan: g.pesan, alasan: AlasanAbsen.belumDiterima);
  }

  /// Keadaan kiriman otomatis lewat QR: mengirim, atau galat [g] dengan tindakan menurut alasannya. Sebelum kiriman dimulai
  /// (sesaat setelah masuk atau setelah alamat diganti) yang tampil sama dengan saat mengirim.
  Widget _kirimOtomatis(ProgramBimbel? program, GalatBimbel? g) {
    if (_mengirim || _memeriksaJenis || g == null) {
      final pesan = !_mengirim || _ulangKe == 0 ? 'Mengirim absenmu' : 'Koneksi terganggu. Mencoba lagi ($_ulangKe dari $maksUlangAbsen)';
      return Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: pesan, lambat: false));
    }
    return _DenganSisaKunci(
      sampai: _terkunciSampai,
      pembangun: (sisa) => PanelGalatAbsen(
        galat: g,
        dariToken: _galatDariToken,
        dalamForm: false,
        mengirim: _mengirim,
        sisaKunci: sisa,
        cobaLagi: _bisaOtomatis ? _kirimUlangToken : null,
        bukaForm: _bukaForm,
        seminar: _seminarEfektif,
        daftarDiTempat: g.alasan == AlasanAbsen.belumDaftar ? _aksiDaftar(program) : null,
        keLangkahAbsen: _aksiLangkahAbsen(program),
      ),
    );
  }

  /// Absen sendiri di pertemuan yang disebut alamatnya; null selama dimuat, saat gagal dimuat, atau bila belum absen.
  Absen? _absenDiPertemuanIni(String pid) {
    final uid = ref.watch(authProvider).value?.uid;
    if (uid == null) return null;
    return ref.watch(absenSayaProvider((programId: pid, uid: uid))).value?.where((a) => a.pertemuanId == widget.pertemuanId).firstOrNull;
  }

  Widget _formKode(String? pid, ProgramBimbel? program, Keanggotaan? anggota) {
    final tema = Theme.of(context).textTheme;
    final g = _galatTampil(pid, anggota);
    final sSudahAda = _sah(widget.pertemuanId, _polaIdPertemuan);

    final seminar = _seminarEfektif;
    // Selama mengirim formulirnya tetap: catatan absen sampai lebih dulu daripada jawaban server, dan panel hasilnya menyusul.
    final absenku = pid != null && !seminar && sSudahAda && !_mengirim ? _absenDiPertemuanIni(pid) : null;
    if (absenku != null) return _SudahAbsen(pertemuan: _labelPertemuan(program, widget.pertemuanId!), waktu: absenku.waktu);
    Widget pilihan;
    if (pid == null) {
      // Bukan anggota bimbel dan tanpa p: hanya seminar yang absennya sedang dibuka yang bisa dipilih.
      pilihan = _DaftarSeminarTerbuka(
        kosong: Kosong(
          ikon: Icons.how_to_reg_outlined,
          judul: 'Belum ada absen untukmu',
          pesan: 'Absen bimbel untuk peserta yang sudah diterima. Absen seminar muncul di sini saat panitia membukanya.',
          aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program')),
        ),
      );
      _pertemuanIdEfektif = null;
    } else if (seminar) {
      _pertemuanIdEfektif = null;
      pilihan = _PilihanSeminar(program: program!);
    } else if (sSudahAda) {
      _pertemuanIdEfektif = widget.pertemuanId;
      pilihan = _KotakPertemuan(_labelPertemuan(program, widget.pertemuanId!));
    } else {
      pilihan = _DaftarPertemuanTerbuka(
        programId: pid,
        program: program,
        anggota: anggota,
        dipilih: _pertemuanDipilih,
        mengirim: _mengirim,
        padaPilih: (id) => setState(() => _pertemuanDipilih = id),
        padaEfektif: (id) => _pertemuanIdEfektif = id,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s5),
        child: Form(
          key: _kunciForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(color: Warna.tinta100, borderRadius: Sudut.rSedang),
                      alignment: Alignment.center,
                      child: const Icon(Icons.pin_outlined, color: Warna.tinta700),
                    ),
                  ),
                  const SizedBox(width: Jarak.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(header: true, child: Text('Absen dengan kode 6 digit', style: tema.titleMedium)),
                        const SizedBox(height: Jarak.s1),
                        Text(
                          'Ketik kode 6 digit yang tampil di layar ${seminar || pid == null ? 'panitia' : 'fasilitator'}. Spasi dan tanda strip boleh dipakai.',
                          style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_infoForm != null) ...[
                const SizedBox(height: Jarak.s4),
                Spanduk(nada: Nada.sorot, ikon: Icons.info_outline, umumkan: true, pesan: _infoForm!),
              ],
              const SizedBox(height: Jarak.s5),
              pilihan,
              if (pid != null) ...[
                const SizedBox(height: Jarak.s5),
                // Kode diketik besar dan di tengah dengan digit selebar sama, supaya mudah dicocokkan dengan layar fasilitator.
                TextFormField(
                  controller: _kontrolKode,
                  enabled: !_mengirim,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  // Keypad angka iOS tidak punya tombol kirim: saat kolom difokus, tombol Kirim di bawahnya ikut digulir ke
                  // atas keyboard (jarak s4 + tinggi tombol 48 + jarak tepi).
                  scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 20 + Jarak.s4 + 48 + 20),
                  autofillHints: null,
                  enableSuggestions: false,
                  autocorrect: false,
                  textAlign: TextAlign.center,
                  style: tema.angka.copyWith(letterSpacing: 4),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 \-]')), LengthLimitingTextInputFormatter(14)],
                  decoration: InputDecoration(
                    labelText: 'Kode 6 digit',
                    // Contohnya di bawah kolom: di dalam kolom, angka sebesar isiannya terbaca sebagai kode yang sudah terisi.
                    helperText: 'Contoh: 123 456',
                    floatingLabelAlignment: FloatingLabelAlignment.center,
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  ),
                  validator: pesanKodeAbsen,
                  onChanged: (_) {
                    if (_galat != null && _terkunciSampai == null) setState(() => _galat = null);
                  },
                  onFieldSubmitted: (_) => _kirimForm(),
                ),
                const SizedBox(height: Jarak.s4),
                // Hanya bagian yang bergantung pada sisa kunci yang berdetak tiap detik, bukan seluruh halaman dan formulir.
                _DenganSisaKunci(
                  sampai: _terkunciSampai,
                  // Kirim tetap aktif selama terkunci: kuncinya bisa sudah dibuka panitia, dan hanya server yang tahu. Percobaan
                  // selama terkunci ditolak server tanpa dihitung.
                  pembangun: (sisa) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (g != null)
                        PanelGalatAbsen(
                          galat: g,
                          dariToken: false,
                          dalamForm: true,
                          mengirim: _mengirim,
                          sisaKunci: sisa,
                          seminar: seminar,
                          daftarDiTempat: g.alasan == AlasanAbsen.belumDaftar ? _aksiDaftar(program) : null,
                          keLangkahAbsen: _aksiLangkahAbsen(program),
                        ),
                      if (_mengirim) const Padding(padding: EdgeInsets.only(bottom: Jarak.s3), child: LinearProgressIndicator()),
                      FilledButton(onPressed: _mengirim ? null : _kirimForm, child: const Text('Kirim')),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Jarak.s2),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                // Panel galat hilang begitu kiriman dimulai dan tombol ini naik ke bawah jari yang menekan Kirim dua kali.
                onPressed: _mengirim ? null : () => context.go(Rute.beranda),
                child: const Text('Ke beranda'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nama pertemuan yang diabsen, dalam kotak tinta muda.
class _KotakPertemuan extends StatelessWidget {
  const _KotakPertemuan(this.pertemuan);

  final String pertemuan;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: Jarak.s3),
    decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.tinta100)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExcludeSemantics(child: Icon(Icons.event_outlined, color: Warna.tinta700)),
        const SizedBox(width: Jarak.s2),
        Expanded(child: Text(pertemuan, style: Theme.of(context).textTheme.titleSmall)),
      ],
    ),
  );
}

/// Pengganti formulir kode bila pertemuannya sudah diabsen, supaya kolom kode yang kosong tidak terbaca sebagai absen yang gagal.
class _SudahAbsen extends StatelessWidget {
  const _SudahAbsen({required this.pertemuan, required this.waktu});

  final String pertemuan;
  final DateTime? waktu;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Jarak.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _KotakPertemuan(pertemuan),
          const SizedBox(height: Jarak.s4),
          Spanduk(
            nada: Nada.sukses,
            pesan: waktu == null ? 'Kamu sudah absen di pertemuan ini.' : 'Kamu sudah absen di pertemuan ini, ${formatTanggalSingkat(waktu!)}.',
          ),
          const SizedBox(height: Jarak.s4),
          FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
        ],
      ),
    ),
  );
}

/// Membangun [pembangun] dengan sisa waktu kunci sementara menurut jam server, yang berdetak tiap detik. Detak hanya
/// diikuti selama [sampai] ada (sedang terkunci), dan hanya bagian di dalam [pembangun] yang dibangun ulang.
class _DenganSisaKunci extends ConsumerWidget {
  const _DenganSisaKunci({required this.sampai, required this.pembangun});

  final DateTime? sampai;
  final Widget Function(Duration? sisa) pembangun;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batas = sampai;
    if (batas == null) return pembangun(null);
    final sisa = batas.difference(ref.watch(sekarangServerProvider));
    return pembangun(sisa.isNegative ? Duration.zero : sisa);
  }
}

/// Daftar pertemuan yang absennya sedang dibuka (kelas apa pun: peserta boleh absen lintas kelas). Widget sendiri supaya
/// detak jam server tiap detik (absen tutup sesuai waktu) hanya membangun ulang daftar ini, bukan seluruh halaman.
class _DaftarPertemuanTerbuka extends ConsumerWidget {
  const _DaftarPertemuanTerbuka({
    required this.programId,
    required this.program,
    required this.anggota,
    required this.dipilih,
    required this.mengirim,
    required this.padaPilih,
    required this.padaEfektif,
  });

  final String programId;
  final ProgramBimbel? program;
  final Keanggotaan? anggota;

  /// Pilihan peserta; null bila belum memilih.
  final String? dipilih;
  final bool mengirim;
  final ValueChanged<String> padaPilih;

  /// Melaporkan pertemuan yang akan dikirim ke halaman induk: pilihan peserta, atau satu-satunya yang terbuka.
  final ValueChanged<String?> padaEfektif;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pertemuan = ref.watch(pertemuanProgramProvider(programId));
    final sekarang = ref.watch(sekarangServerProvider);
    final uid = anggota?.uid;
    final sudah = {
      if (uid != null)
        for (final a in ref.watch(absenSayaProvider((programId: programId, uid: uid))).value ?? const <Absen>[]) a.pertemuanId,
    };
    return pertemuan.when(
      skipLoadingOnReload: true,
      loading: () {
        padaEfektif(dipilih);
        return const Memuat(pesan: 'Memuat absen yang dibuka');
      },
      error: (e, _) {
        padaEfektif(dipilih);
        return PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(programId)));
      },
      data: (daftar) {
        final kelasSaya = anggota?.kelas;
        final terbuka = [
          for (final p in daftar)
            if (p.absenTerbuka(sekarang)) p,
        ]..sort((a, b) {
            final x = a.kelas == kelasSaya ? 0 : 1;
            final y = b.kelas == kelasSaya ? 0 : 1;
            if (x != y) return x.compareTo(y);
            return (a.mulai?.millisecondsSinceEpoch ?? 0).compareTo(b.mulai?.millisecondsSinceEpoch ?? 0);
          });
        final terpilih = dipilih ?? (terbuka.length == 1 ? terbuka.first.id : null);
        padaEfektif(terpilih);
        if (terbuka.isEmpty) {
          return program?.status == StatusProgram.selesai
              ? const Spanduk(
                  pesan: 'Program ini sudah selesai, jadi absen tidak dibuka lagi. Kalau kamu hadir tetapi belum tercatat, hubungi panitia.',
                  ikon: Icons.flag_outlined,
                )
              : const Spanduk(
                  pesan: 'Belum ada absen yang dibuka. Pertemuan akan muncul di sini begitu fasilitator membukanya.',
                  ikon: Icons.hourglass_empty_rounded,
                );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Pilih pertemuan', style: Theme.of(context).textTheme.titleSmall),
            for (final p in terbuka)
              PilihanPertemuan(
                judul: _labelPertemuan(program, p.id),
                keterangan: '${p.kelas == kelasSaya ? 'Kelasmu' : 'Lintas kelas'} · ${sudah.contains(p.id) ? 'kamu sudah absen' : 'absen sampai ${formatJam(p.absenSampai!)}'}',
                terpilih: terpilih == p.id,
                onPilih: mengirim ? null : () => padaPilih(p.id),
              ),
          ],
        );
      },
    );
  }
}

/// Seminar yang diabsen lewat formulir kode: judul dan keadaan absennya. Berdetak tiap detik sendiri supaya keadaan
/// berpindah saat batas absen lewat tanpa membangun ulang formulir.
class _PilihanSeminar extends ConsumerWidget {
  const _PilihanSeminar({required this.program});

  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context).textTheme;
    final sekarang = ref.watch(sekarangServerProvider);
    final terbuka = program.terbit && program.absenSeminarTerbukaPada(sekarang);
    final sampai = program.absenSampai;
    return Container(
      padding: const EdgeInsets.all(Jarak.s3),
      decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.tinta100)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(child: Icon(Icons.event_outlined, color: Warna.tinta700)),
          const SizedBox(width: Jarak.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(program.judul.isEmpty ? 'Seminar' : program.judul, style: tema.titleSmall),
                const SizedBox(height: Jarak.s1),
                Text(
                  terbuka
                      ? 'Absen dibuka${sampai == null ? '' : ' sampai ${formatJam(sampai)}'}.'
                      : 'Absen belum dibuka atau sudah ditutup. Tunggu panitia membukanya.',
                  style: tema.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Seminar yang absennya sedang dibuka, untuk halaman absen tanpa p. Tidak menghalangi: selama memuat atau bila gagal,
/// yang tampil [kosong] (atau tidak ada apa-apa). Tiap seminar membuka `/absen?p=<id>`.
class _DaftarSeminarTerbuka extends ConsumerWidget {
  const _DaftarSeminarTerbuka({this.kosong, this.kartu = false});

  /// Tampil bila tidak ada seminar yang absennya dibuka.
  final Widget? kosong;

  /// Bungkus dengan kartu sendiri (di bawah formulir kode bimbel).
  final bool kartu;

  static bool _sudahHadir(Pendaftar? d) => d != null && d.sudahHadir && d.status == StatusPendaftar.diterima;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semua = ref.watch(programTerbitBimbelProvider).value;
    final sekarang = ref.watch(sekarangServerProvider);
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    final milik = {for (final d in ref.watch(pendaftaranKabarSayaProvider).akunIni.value ?? const <Pendaftar>[]) d.programId: d};
    final daftar = semua == null ? const <ProgramBimbel>[] : seminarAbsenDibuka(semua, sekarang, sertakanUji: admin, milik: milik.keys.toSet());
    if (daftar.isEmpty) return kosong ?? const SizedBox.shrink();
    final tema = Theme.of(context).textTheme;
    final isi = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('Absen seminar', style: tema.titleMedium)),
        const SizedBox(height: Jarak.s1),
        Text('Pilih seminar yang sedang kamu ikuti.', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
        for (final p in daftar)
          PilihanPertemuan(
            judul: p.judul.isEmpty ? 'Seminar' : p.judul,
            keterangan: _sudahHadir(milik[p.id]) ? 'Kamu sudah tercatat hadir' : 'Absen sampai ${formatJam(p.absenSampai!)}',
            terpilih: false,
            onPilih: () => context.push(Rute.absen(programId: p.id)),
          ),
      ],
    );
    if (!kartu) return isi;
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s4),
      child: Card(child: Padding(padding: const EdgeInsets.all(Jarak.s5), child: isi)),
    );
  }
}
