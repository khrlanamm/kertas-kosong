import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/abstrak.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/bimbel/validasi.dart';
import '../../../util/waktu.dart';
import '../../spanduk.dart';
import '../../umum.dart';
import 'komponen_umum.dart';
import 'provider_bersama.dart';

/// Kartu abstrak di layar pertemuan, untuk peserta. Menampilkan salah satu dari: formulir "Tidak sempat hadir? Kirim abstrak" (bila
/// berhak dan belum mengirim), petunjuk bahwa abstrak bisa ditulis begitu rekamannya dipasang, atau abstrak sendiri dengan statusnya
/// (diajukan, diterima dengan poin, ditolak dengan catatan) dan tombol ubah selama belum diterima dan masih bisa dikirim. Abstrak
/// sendiri tetap tampil sesudah pesertanya dipindah ke kelas lain. Selain itu tidak menampilkan apa-apa.
class KartuAbstrak extends ConsumerStatefulWidget {
  const KartuAbstrak({super.key, required this.tampil, required this.pertemuan});

  final TampilProgram tampil;
  final Pertemuan pertemuan;

  @override
  ConsumerState<KartuAbstrak> createState() => _KartuAbstrakState();
}

class _KartuAbstrakState extends ConsumerState<KartuAbstrak> {
  /// Ada tulisan yang belum terkirim. Kartunya tetap tampil walau batas kirim lewat saat peserta masih menulis: tanpa ini
  /// kartu beserta tulisannya lenyap tepat di batas tanpa penjelasan.
  bool _menulis = false;

  @override
  Widget build(BuildContext context) {
    final tampil = widget.tampil;
    final pertemuan = widget.pertemuan;
    if (!tampil.peserta) return const SizedBox.shrink();
    final kelasSendiri = tampil.kelas == pertemuan.kelas;
    final kunci = (pid: tampil.programId, uid: tampil.uid);
    final abstrak = ref.watch(abstrakSayaProvider(kunci));
    final absen = ref.watch(absenSayaProvider(kunci));
    final sekarang = ref.watch(sekarangMenitProvider);

    if (abstrak.hasError || absen.hasError) {
      // Di kelas lain biasanya memang tidak ada abstraknya.
      if (!kelasSendiri) return const SizedBox.shrink();
      final e = abstrak.error ?? absen.error!;
      return _Bungkus(
        child: PesanGalat(
          GalatBimbel.dari(e).pesan,
          ulangi: () {
            ref.invalidate(abstrakSayaProvider(kunci));
            ref.invalidate(absenSayaProvider(kunci));
          },
        ),
      );
    }
    if (!abstrak.hasValue || !absen.hasValue) {
      // Hindari kartu memuat yang tidak berguna untuk pertemuan yang jelas tidak memenuhi syarat.
      final mungkin = kelasSendiri && pertemuan.selesai != null && !sekarang.isBefore(pertemuan.selesai!) && pertemuan.linkRekaman.isNotEmpty;
      return mungkin ? const _Bungkus(child: Memuat(pesan: 'Memeriksa abstrakmu')) : const SizedBox.shrink();
    }

    final dihadiri = [for (final a in absen.requireValue) a.pertemuanId];
    final milikku = abstrak.requireValue.where((a) => a.pertemuanId == pertemuan.id).firstOrNull;
    final alasan = alasanTidakBisaKirim(
      program: tampil.program,
      kelas: tampil.kelas,
      pertemuan: pertemuan,
      pertemuanDihadiri: dihadiri,
      sekarang: sekarang,
    );
    if (milikku == null && alasan != null && !_menulis) {
      // Hanya rekamannya yang belum ada. Selama absennya terbuka, yang diajak dulu adalah absen.
      final tunggu = alasan == SebabTidakBisaKirim.rekamanKosong && tampil.program.poin.abstrak > 0 && !pertemuan.absenTerbuka(sekarang);
      return tunggu ? _Bungkus(child: _TungguRekaman(program: tampil.program, pertemuan: pertemuan)) : const SizedBox.shrink();
    }
    return _Bungkus(
      child: _IsiKartu(
        tampil: tampil,
        pertemuan: pertemuan,
        abstrak: milikku,
        alasan: alasan,
        sudahHadir: dihadiri.contains(pertemuan.id),
        padaMenulis: (ada) {
          if (mounted && ada != _menulis) setState(() => _menulis = ada);
        },
      ),
    );
  }
}

class _Bungkus extends StatelessWidget {
  const _Bungkus({required this.child});

  final Widget child;

  // Jarak dalam sama dengan KartuBagian supaya sejajar dengan kartu lain di layar pertemuan.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s3),
    child: Card(
      child: Padding(padding: EdgeInsets.all(MediaQuery.sizeOf(context).width >= 600 ? Jarak.s5 : Jarak.s4), child: child),
    ),
  );
}

/// Judul kartu dengan penjelasannya, sama untuk formulir dan untuk petunjuk sebelum rekaman dipasang.
class _KepalaKirim extends StatelessWidget {
  const _KepalaKirim(this.penjelasan, {required this.program, required this.pertemuan});

  final String penjelasan;
  final ProgramBimbel program;
  final Pertemuan pertemuan;

  @override
  Widget build(BuildContext context) {
    final batas = batasKirimAbstrak(program, pertemuan);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JudulBagian('Tidak sempat hadir? Kirim abstrak', ikon: Icons.edit_note),
        const SizedBox(height: Jarak.s3),
        Text(
          '$penjelasan Kalau diterima, kamu dapat ${program.poin.abstrak} poin.${batas == null ? '' : ' Batas kirim ${formatTanggalSingkat(batas)}.'}',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup),
        ),
      ],
    );
  }
}

class _TungguRekaman extends StatelessWidget {
  const _TungguRekaman({required this.program, required this.pertemuan});

  final ProgramBimbel program;
  final Pertemuan pertemuan;

  @override
  Widget build(BuildContext context) => _KepalaKirim(
    'Rekaman kelas ini belum dipasang. Setelah ada, kamu bisa menulis ringkasannya di sini.',
    program: program,
    pertemuan: pertemuan,
  );
}

class _IsiKartu extends StatefulWidget {
  const _IsiKartu({
    required this.tampil,
    required this.pertemuan,
    required this.abstrak,
    required this.alasan,
    required this.sudahHadir,
    required this.padaMenulis,
  });

  final TampilProgram tampil;
  final Pertemuan pertemuan;
  final Abstrak? abstrak;

  /// Kenapa abstraknya tidak bisa dikirim sekarang; null bila bisa.
  final SebabTidakBisaKirim? alasan;

  /// Tercatat hadir di pertemuan ini, juga bila [alasan] menyebut hal lain.
  final bool sudahHadir;
  final ValueChanged<bool> padaMenulis;

  @override
  State<_IsiKartu> createState() => _IsiKartuState();
}

class _IsiKartuState extends State<_IsiKartu> {
  bool _mengubah = false;

  /// Kenapa abstrak yang belum diterima tidak bisa diubah.
  String _kalimat(SebabTidakBisaKirim alasan, {required bool ditolak}) => switch (alasan) {
    SebabTidakBisaKirim.sudahHadir => 'Kamu sudah tercatat hadir di pertemuan ini, jadi abstrak ini ${ditolak ? 'tidak perlu diperbaiki' : 'tidak dinilai'}.',
    SebabTidakBisaKirim.programBerakhir => 'Program sudah berakhir, jadi abstrak tidak bisa diubah lagi.',
    SebabTidakBisaKirim.batasLewat => 'Batas waktu mengubah abstrak sudah lewat.',
    SebabTidakBisaKirim.belumSelesai => 'Jadwal pertemuan ini berubah. Abstrak bisa diubah lagi setelah kelasnya selesai.',
    SebabTidakBisaKirim.rekamanKosong => 'Rekaman pertemuan ini sedang tidak tersedia, jadi abstrak belum bisa diubah.',
    SebabTidakBisaKirim.kelasLain => 'Pertemuan ini bukan untuk kelasmu yang sekarang, jadi abstrak ini tidak bisa diubah lagi.',
  };

  @override
  Widget build(BuildContext context) {
    final a = widget.abstrak;
    final alasan = widget.alasan;
    final program = widget.tampil.program;
    final pertemuan = widget.pertemuan;
    if (a == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _KepalaKirim('Tonton rekamannya, lalu tulis ringkasan singkat.', program: program, pertemuan: pertemuan),
          const SizedBox(height: Jarak.s4),
          FormAbstrak(tampil: widget.tampil, pertemuan: pertemuan, awal: null, bisaKirim: alasan == null, padaMenulis: widget.padaMenulis, padaSelesai: () {}),
        ],
      );
    }
    // Selagi formulir ubah terbuka, batas yang lewat hanya mematikan tombol kirimnya.
    final bisaUbah = a.bisaDiubahPeserta && (alasan == null || _mengubah);
    final batas = batasKirimAbstrak(program, pertemuan);
    final gayaRedup = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JudulBagian('Abstrakmu', ikon: Icons.edit_note),
        const SizedBox(height: Jarak.s3),
        Align(alignment: Alignment.centerLeft, child: _StatusAbstrak(abstrak: a, sudahHadir: widget.sudahHadir)),
        if (bisaUbah && alasan == null && batas != null) ...[
          const SizedBox(height: Jarak.s2),
          Text('Bisa diubah sampai ${formatTanggalSingkat(batas)}.', style: gayaRedup),
        ],
        const SizedBox(height: Jarak.s3),
        Text(a.teks),
        if (a.tautan.isNotEmpty) _TautanAbstrak(url: a.tautan),
        if (a.status != StatusAbstrak.diajukan && a.catatan.trim().isNotEmpty) ...[
          const SizedBox(height: Jarak.s3),
          Spanduk(nada: a.status == StatusAbstrak.ditolak ? Nada.peringatan : Nada.info, ikon: Icons.rate_review_outlined, pesan: 'Catatan peninjau: ${a.catatan.trim()}'),
        ],
        if (bisaUbah) ...[
          const SizedBox(height: Jarak.s3),
          if (!_mengubah)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                onPressed: () => setState(() => _mengubah = true),
                icon: const Icon(Icons.edit_outlined),
                label: Text(a.status == StatusAbstrak.ditolak ? 'Perbaiki dan kirim ulang' : 'Ubah abstrak'),
              ),
            )
          else
            FormAbstrak(
              tampil: widget.tampil,
              pertemuan: pertemuan,
              awal: a,
              bisaKirim: alasan == null,
              padaMenulis: widget.padaMenulis,
              padaSelesai: () => setState(() => _mengubah = false),
            ),
        ] else if (a.bisaDiubahPeserta && alasan != null) ...[
          const SizedBox(height: Jarak.s2),
          Text(_kalimat(alasan, ditolak: a.status == StatusAbstrak.ditolak), style: gayaRedup),
        ],
      ],
    );
  }
}

class _StatusAbstrak extends StatelessWidget {
  const _StatusAbstrak({required this.abstrak, required this.sudahHadir});

  final Abstrak abstrak;

  /// Peserta tercatat hadir di pertemuan ini, jadi abstrak yang menunggu tidak akan ditinjau.
  final bool sudahHadir;

  @override
  Widget build(BuildContext context) {
    final (ikon, teks, nada) = switch (abstrak.status) {
      StatusAbstrak.diajukan when sudahHadir => (Icons.info_outline, 'Tidak perlu ditinjau', Nada.info),
      StatusAbstrak.diajukan => (Icons.hourglass_top, 'Diajukan, menunggu tinjauan', Nada.info),
      // Poin yang BENAR-BENAR diberikan saat diterima (tersimpan di dokumen), bukan pengaturan poin program sekarang.
      StatusAbstrak.diterima => (Icons.check_circle_outline, 'Diterima, +${abstrak.poin} poin', Nada.sukses),
      StatusAbstrak.ditolak => (Icons.cancel_outlined, 'Ditolak', Nada.bahaya),
    };
    return Semantics(
      label: 'Status abstrak: $teks',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: 6),
        decoration: BoxDecoration(color: nada.latar, borderRadius: Sudut.rPil, border: Border.all(color: nada.garis)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, color: nada.ikon, size: 18),
            const SizedBox(width: 6),
            Flexible(child: Text(teks, style: TextStyle(color: nada.teks, fontWeight: FontWeight.w700))),
          ],
        ),
      ),
    );
  }
}

class _TautanAbstrak extends ConsumerWidget {
  const _TautanAbstrak({required this.url});

  final String url;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = hostDari(url);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: host == null
          ? const Text('Tautan tidak valid.')
          : Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                onPressed: () => bukaTautanLuar(context, ref, url),
                icon: const Icon(Icons.open_in_new),
                label: Text('Tautan: $host'),
              ),
            ),
    );
  }
}

/// Formulir abstrak: teks 100 sampai 1500 karakter dengan penghitung dan tautan opsional. [awal] mengisi ulang abstrak yang
/// diubah. Tombol dinonaktifkan selama mengirim; galat server tampil sebagai pesan Indonesia.
class FormAbstrak extends ConsumerStatefulWidget {
  const FormAbstrak({
    super.key,
    required this.tampil,
    required this.pertemuan,
    required this.awal,
    required this.bisaKirim,
    required this.padaMenulis,
    required this.padaSelesai,
  });

  final TampilProgram tampil;
  final Pertemuan pertemuan;
  final Abstrak? awal;

  /// False setelah batas kirim lewat: tulisan tetap bisa dibaca dan disalin.
  final bool bisaKirim;

  /// Ada atau tidaknya tulisan yang belum terkirim.
  final ValueChanged<bool> padaMenulis;

  /// Dipanggil setelah berhasil terkirim.
  final VoidCallback padaSelesai;

  @override
  ConsumerState<FormAbstrak> createState() => _FormAbstrakState();
}

class _FormAbstrakState extends ConsumerState<FormAbstrak> {
  final _kunci = GlobalKey<FormState>();
  late final TextEditingController _teks;
  late final TextEditingController _tautan;
  bool _sibuk = false;
  late final PenandaSuntingan _penanda;
  bool _menulis = false;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _teks = TextEditingController(text: widget.awal?.teks ?? '')..addListener(_periksaTulisan);
    _tautan = TextEditingController(text: widget.awal?.tautan ?? '')..addListener(_periksaTulisan);
  }

  void _periksaTulisan() => _aturMenulis(_teks.text != (widget.awal?.teks ?? '') || _tautan.text != (widget.awal?.tautan ?? ''));

  /// Ringkasan ditulis lama, sering sambil membuka rekaman di aplikasi lain: Back dan menu harus bertanya dulu.
  void _aturMenulis(bool ada) {
    _penanda.atur(this, ada, lingkup: Rute.pertemuan(widget.tampil.programId, widget.pertemuan.id));
    if (ada == _menulis) return;
    _menulis = ada;
    widget.padaMenulis(ada);
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    _teks.dispose();
    _tautan.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (!(_kunci.currentState?.validate() ?? false)) return;
    final tautan = _tautan.text.trim();
    setState(() => _sibuk = true);
    try {
      final status = await ref
          .read(fungsiBimbelProvider)
          .kirimAbstrak(
            programId: widget.tampil.programId,
            pertemuanId: widget.pertemuan.id,
            teks: normalTeksPanjang(_teks.text),
            tautan: tautan.isEmpty ? null : tautan,
          );
      if (!mounted) return;
      _aturMenulis(false);
      tampilkanPesan(
        context,
        status == StatusAbstrak.diterima ? 'Abstrakmu diterima.' : 'Abstrak terkirim. Fasilitator kelasmu akan meninjaunya.',
      );
      widget.padaSelesai();
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ubah = widget.awal != null;
    return Form(
      key: _kunci,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _teks,
            enabled: !_sibuk,
            minLines: 5,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(labelText: 'Ringkasan pertemuan', alignLabelWithHint: true),
            validator: pesanAbstrak,
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _teks,
            builder: (context, v, _) {
              final n = hitungKarakterTeks(v.text);
              // Kolom kosong belum salah: merah baru muncul setelah ada isi yang kurang atau melewati batas.
              final wajar = n == 0 || (n >= Kontrak.batasAbstrakMin && n <= Kontrak.batasAbstrakMaks);
              return Padding(
                padding: const EdgeInsets.only(top: Jarak.s1, left: Jarak.s1),
                child: Text(
                  '$n dari ${Kontrak.batasAbstrakMaks} karakter (minimal ${Kontrak.batasAbstrakMin})',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: wajar ? Warna.teksRedup : Warna.salah, fontWeight: wajar ? FontWeight.normal : FontWeight.w600),
                ),
              );
            },
          ),
          const SizedBox(height: Jarak.s3),
          TextFormField(
            controller: _tautan,
            enabled: !_sibuk,
            keyboardType: TextInputType.url,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(labelText: 'Tautan pendukung (opsional)', hintText: 'https://'),
            validator: (v) => tautanAbstrakValid((v ?? '').trim()) ? null : 'Tautan harus diawali https:// dan berupa alamat situs yang sah.',
          ),
          const SizedBox(height: Jarak.s4),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _sibuk || !widget.bisaKirim ? null : _kirim,
              icon: _sibuk ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_outlined),
              label: Text(_sibuk ? 'Mengirim' : (ubah ? 'Simpan perubahan' : 'Kirim abstrak')),
            ),
          ),
          if (!widget.bisaKirim)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s2),
              child: Text(
                'Abstrak pertemuan ini sudah tidak bisa dikirim. Tulisanmu masih bisa disalin dari sini.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.salah),
              ),
            ),
          if (ubah && !_sibuk)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                onPressed: widget.padaSelesai,
                child: const Text('Batal'),
              ),
            ),
        ],
      ),
    );
  }
}
