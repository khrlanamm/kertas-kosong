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
import '../../../data/providers.dart' show authProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/titipan_token_absen.dart';
import '../../../util/bimbel/validasi.dart';
import '../../../util/peramban.dart' show adalahBrowserDalamAplikasi;
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'panel_absen.dart';
import 'provider_peserta.dart';

/// Berapa kali kiriman otomatis diulang bila galatnya sementara (setelah percobaan pertama).
const int maksUlangAbsen = 3;

/// Galat sementara yang boleh diulang otomatis pada jalur token: jaringan putus (`unavailable`, `deadline-exceeded`) dan
/// transaksi yang dibatalkan Firestore karena beban (`aborted`, hasil sah saat banyak peserta memindai bersamaan). Kiriman
/// token idempoten (`sudahAbsen`) dan transaksi yang dibatalkan tidak menulis apa pun, jadi aman diulang. Galat kontrak
/// tidak pernah diulang.
bool galatJaringan(GalatBimbel g) => g.kode == 'unavailable' || g.kode == 'deadline-exceeded' || g.kode == 'aborted';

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
/// dengan pertemuan dari parameter s atau dipilih dari absensi yang sedang dibuka. Token tidak pernah ditampilkan,
/// dicatat, atau disimpan: begitu terbaca ke memori, alamat diganti menjadi `/absen?p&s` tanpa k (juga di riwayat peramban).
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
  bool _otomatisMulai = false;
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

  bool get _adaToken => (_token ?? '').isNotEmpty;
  bool get _tokenDiAlamat => (widget.token ?? '').isNotEmpty;
  bool get _tujuanSah => _sah(widget.programId, _polaIdProgram) && _sah(widget.pertemuanId, _polaIdPertemuan);
  bool get _bisaOtomatis => _adaToken && _tujuanSah && _sah(_token, _polaToken);

  @override
  void initState() {
    super.initState();
    _token = _tokenDiAlamat ? widget.token : ref.read(titipanTokenAbsenProvider).ambil(widget.programId, widget.pertemuanId);
    _modeForm = !_adaToken;
    if (_adaToken && !_bisaOtomatis) {
      // Tautan rusak atau terpotong: perlakukan seperti kode kedaluwarsa, jangan mengirim apa pun.
      _galat = const GalatBimbel(kode: 'invalid-argument', pesan: 'Kode tidak valid atau sudah kedaluwarsa.', alasan: AlasanAbsen.kodeTidakValid);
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
    final sid = widget.pertemuanId!;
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

  void _kirimToken() => unawaited(_kirim(programId: widget.programId!, pertemuanId: widget.pertemuanId!, token: _token));

  /// Satu kiriman. Tombol dan kirim ulang manual tidak menggandakan karena [_mengirim] diperiksa dan diset sebelum await.
  Future<void> _kirim({required String programId, required String pertemuanId, String? token, String? kode}) async {
    if (_mengirim) return;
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
      setState(() {
        _hasil = hasil;
        _mengirim = false;
        _terkunciSampai = null;
      });
    } catch (e) {
      final g = GalatBimbel.dari(e);
      if (!mounted) return;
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
    if (_bisaOtomatis) _kirimToken();
  }

  void _bukaForm() => setState(() {
    _modeForm = true;
    _galat = null;
    _terkunciSampai = null;
  });

  Future<void> _kirimForm() async {
    if (_mengirim) return;
    if (!(_kunciForm.currentState?.validate() ?? false)) return;
    final pid = _programIdEfektif;
    final sid = _pertemuanIdEfektif;
    if (pid == null || sid == null) {
      tampilkanPesan(context, 'Pilih pertemuan yang absennya sedang dibuka.', galat: true);
      return;
    }
    await _kirim(programId: pid, pertemuanId: sid, kode: normalKodeEnamDigit(_kontrolKode.text));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final dalamAplikasi = adalahBrowserDalamAplikasi(ref.watch(agenPenggunaProvider));
    // Program dari parameter p; bila tidak ada, dari keanggotaan (tidak menunggu program selesai dimuat).
    final anggota = ref.watch(keanggotaanSayaProvider);
    final keanggotaan = anggota.value;
    final pid = _sah(widget.programId, _polaIdProgram) ? widget.programId : (keanggotaan?.programId.isNotEmpty ?? false) ? keanggotaan!.programId : null;
    final anggotaMemuat = pid == null && anggota.isLoading;
    _programIdEfektif = pid;
    final program = pid == null ? null : ref.watch(programBimbelProvider(pid)).value;

    final Widget isi = auth.when(
      loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: 'Memeriksa akunmu')),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(authProvider)),
      data: (user) => user == null ? _perluMasuk() : _konten(pid, program, keanggotaan, anggotaMemuat),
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

  Widget _konten(String? pid, ProgramBimbel? program, Keanggotaan? anggota, bool anggotaMemuat) {
    final hasil = _hasil;
    if (hasil != null) {
      final sid = _pertemuanIdEfektif ?? widget.pertemuanId;
      return PanelBerhasilAbsen(hasil: hasil, pertemuan: sid != null && _sah(sid, _polaIdPertemuan) ? _labelPertemuan(program, sid) : null);
    }
    if (!_modeForm) return _kirimOtomatis();
    if (anggotaMemuat) return const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: 'Memeriksa keanggotaanmu'));
    return _formKode(pid, program, anggota);
  }

  /// Keadaan kiriman otomatis lewat QR: mengirim, atau galat dengan tindakan menurut alasannya. Sebelum kiriman dimulai
  /// (sesaat setelah masuk atau setelah alamat diganti) yang tampil sama dengan saat mengirim.
  Widget _kirimOtomatis() {
    final g = _galat;
    if (_mengirim || g == null) {
      final pesan = !_mengirim || _ulangKe == 0 ? 'Mengirim absenmu' : 'Koneksi terganggu. Mencoba lagi ($_ulangKe dari $maksUlangAbsen)';
      return Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: pesan));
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
      ),
    );
  }

  Widget _formKode(String? pid, ProgramBimbel? program, Keanggotaan? anggota) {
    final tema = Theme.of(context).textTheme;
    final g = _galat;
    final sSudahAda = _sah(widget.pertemuanId, _polaIdPertemuan);

    Widget pilihan;
    if (pid == null) {
      pilihan = Kosong(
        ikon: Icons.how_to_reg_outlined,
        judul: 'Kamu belum terdaftar',
        pesan: 'Absen hanya untuk peserta program bimbel yang sudah diterima.',
        aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program')),
      );
      _pertemuanIdEfektif = null;
    } else if (sSudahAda) {
      _pertemuanIdEfektif = widget.pertemuanId;
      pilihan = Container(
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: Jarak.s3),
        decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.tinta100)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(child: Icon(Icons.event_outlined, color: Warna.tinta700)),
            const SizedBox(width: Jarak.s2),
            Expanded(child: Text(_labelPertemuan(program, widget.pertemuanId!), style: tema.titleSmall)),
          ],
        ),
      );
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
                          'Ketik kode 6 digit yang tampil di layar fasilitator. Spasi dan tanda strip boleh dipakai.',
                          style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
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
                  autofillHints: null,
                  enableSuggestions: false,
                  autocorrect: false,
                  textAlign: TextAlign.center,
                  style: tema.angka.copyWith(letterSpacing: 4),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 \-]')), LengthLimitingTextInputFormatter(14)],
                  decoration: InputDecoration(
                    labelText: 'Kode 6 digit',
                    hintText: '123 456',
                    hintStyle: tema.angka.copyWith(letterSpacing: 4, color: Warna.tinta300),
                    floatingLabelAlignment: FloatingLabelAlignment.center,
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  ),
                  validator: pesanKodeAbsen,
                  onFieldSubmitted: (_) => _kirimForm(),
                ),
                const SizedBox(height: Jarak.s4),
                // Hanya bagian yang bergantung pada sisa kunci yang berdetak tiap detik, bukan seluruh halaman dan formulir.
                _DenganSisaKunci(
                  sampai: _terkunciSampai,
                  pembangun: (sisa) {
                    final terkunci = sisa != null && sisa > Duration.zero;
                    final bisaKirim = !_mengirim && !terkunci;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (g != null) PanelGalatAbsen(galat: g, dariToken: false, dalamForm: true, mengirim: _mengirim, sisaKunci: sisa),
                        if (_mengirim) const Padding(padding: EdgeInsets.only(bottom: Jarak.s3), child: LinearProgressIndicator()),
                        FilledButton(onPressed: bisaKirim ? _kirimForm : null, child: const Text('Kirim')),
                      ],
                    );
                  },
                ),
              ],
              const SizedBox(height: Jarak.s2),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => context.go(Rute.beranda),
                child: const Text('Ke beranda'),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    return pertemuan.when(
      skipLoadingOnReload: true,
      loading: () {
        padaEfektif(dipilih);
        return const Memuat(pesan: 'Memuat absensi yang dibuka');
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
          return Spanduk(
            pesan: 'Belum ada absensi yang dibuka. Tunggu fasilitator membuka absen, lalu muat ulang daftar ini.',
            ikon: Icons.hourglass_empty_rounded,
            aksi: OutlinedButton.icon(onPressed: () => ref.invalidate(pertemuanProgramProvider(programId)), icon: const Icon(Icons.refresh), label: const Text('Muat ulang')),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Pilih pertemuan', style: Theme.of(context).textTheme.titleSmall),
            for (final p in terbuka)
              PilihanPertemuan(
                judul: _labelPertemuan(program, p.id),
                keterangan: p.kelas == kelasSaya ? 'Kelasmu · absen sampai ${formatJam(p.absenSampai!)}' : 'Lintas kelas · absen sampai ${formatJam(p.absenSampai!)}',
                terpilih: terpilih == p.id,
                onPilih: mengirim ? null : () => padaPilih(p.id),
              ),
          ],
        );
      },
    );
  }
}
