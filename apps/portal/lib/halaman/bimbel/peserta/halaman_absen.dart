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
import '../../../util/bimbel/validasi.dart';
import '../../../util/peramban.dart' show adalahBrowserDalamAplikasi;
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/umum.dart';
import 'panel_absen.dart';
import 'provider_peserta.dart';

/// Berapa kali kiriman otomatis diulang bila galatnya jaringan (setelah percobaan pertama).
const int maksUlangAbsen = 3;

/// Kode galat Firebase yang dianggap galat jaringan dan boleh diulang. Galat kontrak tidak pernah diulang.
bool galatJaringan(GalatBimbel g) => g.kode == 'unavailable' || g.kode == 'deadline-exceeded';

/// Kunci sementara bila server tidak menyebut sisa waktunya.
const Duration kunciBawaan = Duration(minutes: 5);

final RegExp _polaIdProgram = RegExp(Kontrak.polaIdDokumenAman);
final RegExp _polaIdPertemuan = RegExp(Kontrak.polaIdPertemuan);
final RegExp _polaToken = RegExp(Kontrak.polaToken);

bool _sah(String? v, RegExp pola) => v != null && pola.hasMatch(v);

/// Halaman absen (`/absen?p&s&k`). Bila p, s, dan k ada dan pengguna sudah masuk, absen dikirim OTOMATIS satu kali
/// (percobaan ulang 3x untuk galat jaringan; "sudah absen" dianggap sukses). Tanpa k, peserta mengetik kode 6 digit
/// dengan pertemuan dari parameter s atau dipilih dari absensi yang sedang dibuka. Token tidak pernah ditampilkan,
/// dicatat, atau disimpan.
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

  // Terakhir dihitung saat membangun; dipakai kiriman formulir.
  String? _programIdEfektif;
  String? _pertemuanIdEfektif;

  bool get _adaToken => (widget.token ?? '').isNotEmpty;
  bool get _tujuanSah => _sah(widget.programId, _polaIdProgram) && _sah(widget.pertemuanId, _polaIdPertemuan);
  bool get _bisaOtomatis => _adaToken && _tujuanSah && _sah(widget.token, _polaToken);

  @override
  void initState() {
    super.initState();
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
  void dispose() {
    _langgananAuth?.close();
    _kontrolKode.dispose();
    super.dispose();
  }

  /// Kirim otomatis satu kali, hanya setelah pengguna masuk.
  void _cobaMulaiOtomatis(Object? pengguna) {
    if (_otomatisMulai || pengguna == null || !_bisaOtomatis) return;
    _otomatisMulai = true;
    scheduleMicrotask(() {
      if (mounted) _kirim(programId: widget.programId!, pertemuanId: widget.pertemuanId!, token: widget.token);
    });
  }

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

  /// Ulangi [kirim] untuk galat jaringan sampai [maksUlangAbsen] kali, dengan jeda singkat yang membesar.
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
      }
    }
  }

  void _kirimUlangToken() {
    if (_bisaOtomatis) _kirim(programId: widget.programId!, pertemuanId: widget.pertemuanId!, token: widget.token);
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

  String _labelPertemuan(ProgramBimbel? program, String id) {
    final urai = Pertemuan.uraiId(id);
    if (urai == null) return 'Pertemuan';
    final mapel = program?.namaMapel(urai.mapel) ?? urai.mapel.toUpperCase();
    return '$mapel, Fase ${urai.fase}, Kelas ${urai.kelas}';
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
      appBar: AppBar(title: const Text('Absen'), actions: const [MenuAkun()]),
      body: ListView(
        children: [
          Lebar(
            maks: 560,
            padding: const EdgeInsets.all(16),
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
      onPressed: () => context.go(Rute.masuk(ke: Rute.absen(programId: widget.programId, pertemuanId: widget.pertemuanId, token: widget.token))),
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

  /// Keadaan kiriman otomatis lewat QR: mengirim, atau galat dengan tindakan menurut alasannya.
  Widget _kirimOtomatis() {
    if (_mengirim) {
      final pesan = _ulangKe == 0 ? 'Mengirim absenmu' : 'Koneksi terganggu. Mencoba lagi ($_ulangKe dari $maksUlangAbsen)';
      return Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: pesan));
    }
    final g = _galat;
    if (g == null) return const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: 'Menyiapkan absenmu'));
    return PanelGalatAbsen(
      galat: g,
      dariToken: _galatDariToken,
      dalamForm: false,
      mengirim: _mengirim,
      sisaKunci: _sisaKunci(),
      cobaLagi: _bisaOtomatis ? _kirimUlangToken : null,
      bukaForm: _bukaForm,
    );
  }

  /// Sisa kunci sementara menurut jam server; null bila tidak sedang terkunci. Hanya berdetak saat terkunci.
  Duration? _sisaKunci() {
    final sampai = _terkunciSampai;
    if (sampai == null) return null;
    final sisa = sampai.difference(ref.watch(sekarangServerProvider));
    return sisa.isNegative ? Duration.zero : sisa;
  }

  Widget _formKode(String? pid, ProgramBimbel? program, Keanggotaan? anggota) {
    final tema = Theme.of(context).textTheme;
    final g = _galat;
    final sisa = _sisaKunci();
    final terkunci = sisa != null && sisa > Duration.zero;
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
      pilihan = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(child: Icon(Icons.event_outlined)),
          const SizedBox(width: 8),
          Expanded(child: Text(_labelPertemuan(program, widget.pertemuanId!), style: const TextStyle(fontWeight: FontWeight.w700))),
        ],
      );
    } else {
      pilihan = _pilihPertemuan(pid, program, anggota);
    }

    final bisaKirim = pid != null && !_mengirim && !terkunci;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _kunciForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text('Absen dengan kode 6 digit', style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
              const SizedBox(height: 4),
              const Text('Ketik kode 6 digit yang tampil di layar fasilitator. Spasi dan tanda strip boleh dipakai.'),
              const SizedBox(height: 16),
              pilihan,
              if (pid != null) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _kontrolKode,
                  enabled: !_mengirim,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: null,
                  enableSuggestions: false,
                  autocorrect: false,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 \-]')), LengthLimitingTextInputFormatter(14)],
                  decoration: const InputDecoration(labelText: 'Kode 6 digit', hintText: '123 456'),
                  validator: pesanKodeAbsen,
                  onFieldSubmitted: (_) => _kirimForm(),
                ),
                const SizedBox(height: 12),
                if (g != null) PanelGalatAbsen(galat: g, dariToken: false, dalamForm: true, mengirim: _mengirim, sisaKunci: sisa),
                if (_mengirim) const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
                FilledButton(onPressed: bisaKirim ? _kirimForm : null, child: const Text('Kirim')),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Daftar pertemuan yang absennya sedang dibuka (kelas apa pun: peserta boleh absen lintas kelas).
  Widget _pilihPertemuan(String pid, ProgramBimbel? program, Keanggotaan? anggota) {
    final pertemuan = ref.watch(pertemuanProgramProvider(pid));
    final sekarang = ref.watch(sekarangServerProvider);
    return pertemuan.when(
      skipLoadingOnReload: true,
      loading: () {
        _pertemuanIdEfektif = _pertemuanDipilih;
        return const Memuat(pesan: 'Memuat absensi yang dibuka');
      },
      error: (e, _) {
        _pertemuanIdEfektif = _pertemuanDipilih;
        return PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(pid)));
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
        final dipilih = _pertemuanDipilih ?? (terbuka.length == 1 ? terbuka.first.id : null);
        _pertemuanIdEfektif = dipilih;
        if (terbuka.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Belum ada absensi yang dibuka. Tunggu fasilitator membuka absen, lalu muat ulang daftar ini.'),
              const SizedBox(height: 8),
              OutlinedButton.icon(onPressed: () => ref.invalidate(pertemuanProgramProvider(pid)), icon: const Icon(Icons.refresh), label: const Text('Muat ulang')),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pilih pertemuan', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            for (final p in terbuka)
              PilihanPertemuan(
                judul: _labelPertemuan(program, p.id),
                keterangan: p.kelas == kelasSaya ? 'Kelasmu · absen sampai ${formatJam(p.absenSampai!)}' : 'Lintas kelas · absen sampai ${formatJam(p.absenSampai!)}',
                terpilih: dipilih == p.id,
                onPilih: _mengirim ? null : () => setState(() => _pertemuanDipilih = p.id),
              ),
          ],
        );
      },
    );
  }
}
