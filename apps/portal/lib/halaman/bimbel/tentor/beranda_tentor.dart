import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart' show TandaJadwalDigeser;
import '../../../widget/bimbel/bersama/komponen_umum.dart'
    show AksesMeet, GalatSebaris, JudulBagian, StatusTampil, TombolMeet, aksesMeet, pertemuanSelesai, statusTampil, teksWaktuPertemuan;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/konten.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../daftar/bagian_seminar.dart';
import '../../kabar/kartu_kabar_terbaru.dart';
import '../konsultasi/kartu_konsultasi.dart';
import 'providers_tentor.dart';

/// Lebar mulai dari mana kartu slot tampil dua kolom.
const double _lebarDuaKolom = 760;

/// Beranda tentor: kartu per slot (kelas dan mapel) milik tentor dengan tiga pertemuan (satu per fase) sebagai garis waktu:
/// jadwal, jumlah materi, rekaman, dan jumlah hadir; tombol Meet mulai sehari sebelum kelasnya, kelola materi, dan detail
/// pertemuan; kabar terbaru (bila ada); ringkasan soal bank;
/// Konsultasi Jurusan (bila dibuka); panduan tentor dari panitia. Program yang sudah selesai ditampilkan baca saja.
///
/// Tanpa Scaffold sendiri: bilah atas dan menu disediakan `AnggotaShell`.
class BerandaTentor extends ConsumerWidget {
  const BerandaTentor({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = konteks.program;
    final uid = konteks.keanggotaan.uid;
    final sekarang = ref.watch(sekarangMenitProvider);
    final bacaSaja = program == null || program.sudahBerakhir(sekarang);
    final slot = ref.watch(slotSayaProvider);
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    // Sesudah program berakhir tautan Meet tidak bisa dibaca anggota lagi (A-222).
    final meet = bacaSaja ? null : ref.watch(meetProgramProvider(konteks.programId));
    final adaJudul = program != null && program.judul.trim().isNotEmpty;

    return ListView(
      children: [
        Lebar(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KepalaHalaman(judul: adaJudul ? program.judul : 'Beranda tentor', keterangan: adaJudul ? 'Beranda tentor' : null),
              // Absen seminar yang sedang dibuka selalu paling atas.
              const BagianSeminar.spanduk(jarakBawah: Jarak.s5),
              if (bacaSaja) ...[
                const Spanduk(
                  ikon: Icons.flag_outlined,
                  pesan: 'Program ini sudah selesai. Kamu masih bisa melihat dan mengunduh materi, tetapi tidak bisa mengubahnya lagi.',
                ),
                const SizedBox(height: Jarak.s5),
              ],
              const JudulBagian('Slot mengajarmu', ikon: Icons.event_note_outlined),
              const SizedBox(height: Jarak.s3),
              slot.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(Jarak.s6),
                  child: Memuat(pesan: 'Memuat jadwal mengajarmu'),
                ),
                error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(slotProgramProvider(konteks.programId))),
                data: (semua) {
                  final milikku = [
                    for (final s in semua)
                      if (s.tentornya(uid)) s,
                  ];
                  if (milikku.isEmpty) {
                    return const Kosong(
                      ikon: Icons.event_seat_outlined,
                      judul: 'Belum ada slot untukmu',
                      pesan: 'Panitia belum menempatkanmu di kelas dan mapel. Jadwal mengajarmu muncul di sini setelah ditempatkan.',
                    );
                  }
                  if (pertemuan.hasError && !pertemuan.hasValue) {
                    return PesanGalat(GalatBimbel.dari(pertemuan.error!).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)));
                  }
                  // Selama pertemuan belum tiba, kartu slot tetap tampil dengan keterangan "memuat" (tanpa animasi).
                  final peta = pertemuan.hasValue ? {for (final p in pertemuan.requireValue) p.id: p} : null;
                  final daftarMeet = meet == null || meet.hasError ? null : meet.value;
                  final petaMeet = daftarMeet == null ? null : {for (final m in daftarMeet) m.id: m};
                  // Layar lebar: dua kartu slot berdampingan supaya baris pertemuan tidak memanjang tanpa isi.
                  final kartu = LayoutBuilder(
                    builder: (context, box) {
                      final dua = milikku.length > 1 && box.maxWidth >= _lebarDuaKolom;
                      final lebar = dua ? (box.maxWidth - Jarak.s4) / 2 : box.maxWidth;
                      return Wrap(
                        spacing: Jarak.s4,
                        runSpacing: Jarak.s4,
                        children: [
                          for (final s in milikku)
                            SizedBox(
                              width: lebar,
                              child: _KartuSlot(konteks: konteks, program: program, slot: s, pertemuan: peta, meet: petaMeet, bacaSaja: bacaSaja, sekarang: sekarang),
                            ),
                        ],
                      );
                    },
                  );
                  if (!(meet?.hasError ?? false)) return kartu;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GalatSebaris('Tautan Meet belum bisa dimuat.', ulangi: () => ref.invalidate(meetProgramProvider(konteks.programId))),
                      const SizedBox(height: Jarak.s3),
                      kartu,
                    ],
                  );
                },
              ),
              const SizedBox(height: Jarak.s6),
              const BagianSeminar(jarakBawah: Jarak.s4, spanduk: false),
              const KartuKabarTerbaru(jarakBawah: Jarak.s4),
              _KartuSoalSaya(uid: uid),
              if (program?.konsultasiTerbuka ?? false) ...[const SizedBox(height: Jarak.s4), const KartuKonsultasi()],
              const SizedBox(height: Jarak.s4),
              _KartuPanduan(program: program),
              const SizedBox(height: Jarak.s4),
              const _KartuPenjelasan(),
            ],
          ),
        ),
      ],
    );
  }
}

class _KartuSlot extends StatelessWidget {
  const _KartuSlot({
    required this.konteks,
    required this.program,
    required this.slot,
    required this.pertemuan,
    required this.meet,
    required this.bacaSaja,
    required this.sekarang,
  });

  final KonteksSaya konteks;
  final ProgramBimbel? program;
  final Slot slot;

  /// Null selama daftar pertemuan belum tiba.
  final Map<String, Pertemuan>? pertemuan;

  /// Null selama tautan Meet belum terbaca, gagal dimuat, atau programnya sudah berakhir.
  final Map<String, Meet>? meet;
  final bool bacaSaja;
  final DateTime sekarang;

  String get _namaMapel {
    for (final m in program?.mapel ?? const <Mapel>[]) {
      if (m.id == slot.mapel) return m.nama.isEmpty ? slot.mapel : m.nama;
    }
    return slot.mapel;
  }

  @override
  Widget build(BuildContext context) {
    final fase = [...?program?.fase]..sort((a, b) => a.no.compareTo(b.no));
    final fasilitator = [
      for (final o in slot.fasilitator)
        if (o.nama.isNotEmpty) o.nama,
    ];
    return KartuBagian(
      judul: 'Kelas ${slot.kelas} · $_namaMapel',
      keterangan: fasilitator.isEmpty ? 'Fasilitator belum ditentukan.' : 'Fasilitator: ${fasilitator.join(', ')}',
      ikon: Icons.class_outlined,
      child: fase.isEmpty
          ? const Text('Panitia belum menyusun fase untuk program ini.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, f) in fase.indexed)
                  _BarisPertemuan(
                    konteks: konteks,
                    slot: slot,
                    fase: f,
                    pertemuan: pertemuan?[Pertemuan.buatId(slot.kelas, slot.mapel, f.no)],
                    meet: meet,
                    memuat: pertemuan == null,
                    bacaSaja: bacaSaja,
                    sekarang: sekarang,
                    pertama: i == 0,
                    terakhir: i == fase.length - 1,
                  ),
              ],
            ),
    );
  }
}

/// Lebar kolom garis waktu di kiri baris pertemuan.
const double _kolomGaris = 28;

/// Satu pertemuan pada garis waktu slot: titik keadaan di kiri, lalu nama fase, status, info, dan tombol materi. Baris
/// dipisah garis tipis, bukan kotak di dalam kotak.
class _BarisPertemuan extends ConsumerWidget {
  const _BarisPertemuan({
    required this.konteks,
    required this.slot,
    required this.fase,
    required this.pertemuan,
    required this.meet,
    required this.memuat,
    required this.bacaSaja,
    required this.sekarang,
    required this.pertama,
    required this.terakhir,
  });

  final KonteksSaya konteks;
  final Slot slot;
  final Fase fase;
  final Pertemuan? pertemuan;
  final Map<String, Meet>? meet;

  /// Daftar pertemuan belum tiba.
  final bool memuat;
  final bool bacaSaja;
  final DateTime sekarang;
  final bool pertama;
  final bool terakhir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context).textTheme;
    final p = pertemuan;
    final id = Pertemuan.buatId(slot.kelas, slot.mapel, fase.no);
    final kunci = (programId: konteks.programId, pertemuanId: id);
    final namaFase = Fase.label(fase.no, fase.nama);
    final mulai = p?.mulai;
    final sudahMulai = mulai != null && !sekarang.isBefore(mulai);
    final materi = p == null ? null : ref.watch(materiTentorProvider(kunci));
    final hadir = p != null && sudahMulai ? ref.watch(hadirTentorProvider(kunci)) : null;
    final hostRekaman = p == null ? null : hostDari(p.linkRekaman);
    final status = p == null ? null : statusTampil(p, sekarang, programAktif: !bacaSaja);
    // Tombol Meet hanya pada hari mengajar, supaya kartunya tidak bertambah tinggi sepanjang fase.
    final dekat = p != null && mulai != null && !pertemuanSelesai(p, sekarang) && mulai.difference(sekarang) <= const Duration(hours: 24);
    final tautan = meet?[id];

    final isi = Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(namaFase, style: tema.titleSmall),
              if (status != null) _LabelStatus(status),
            ],
          ),
          const SizedBox(height: Jarak.s2),
          _Info(ikon: Icons.event_outlined, teks: memuat ? 'Jadwal: memuat...' : (p == null || mulai == null ? 'Belum dijadwalkan' : teksWaktuPertemuan(p))),
          if (p?.geserTerakhir != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s2),
              child: TandaJadwalDigeser(pertemuan: p!, jarakAtas: Jarak.s1),
            ),
          if (memuat)
            const SizedBox.shrink()
          else if (p == null)
            const _Info(ikon: Icons.info_outline, teks: 'Pertemuan ini belum disiapkan panitia.')
          else ...[
            _Info(
              ikon: Icons.folder_open_outlined,
              teks: materi!.when(
                loading: () => 'Materi: memuat...',
                error: (_, _) => 'Materi: tidak bisa dimuat',
                data: (d) => d.isEmpty ? 'Belum ada materi' : '${d.length} materi',
              ),
            ),
            _Info(
              ikon: Icons.videocam_outlined,
              teks: p.adaRekaman ? (hostRekaman == null ? 'Rekaman sudah ada' : 'Rekaman sudah ada ($hostRekaman)') : 'Rekaman belum ada',
            ),
            if (hadir != null)
              _Info(
                ikon: Icons.how_to_reg_outlined,
                teks: hadir.when(loading: () => 'Hadir: memuat...', error: (_, _) => 'Jumlah hadir belum tersedia', data: (d) => 'Hadir: ${d.length} peserta'),
              ),
          ],
          const SizedBox(height: Jarak.s2),
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (dekat && meet != null) TombolMeet(pertemuan: p, meet: tautan, sekarang: sekarang),
              FilledButton.tonalIcon(
                onPressed: p == null ? null : () => context.push(Rute.kelolaMateri(konteks.programId, id)),
                icon: const Icon(Icons.folder_copy_outlined),
                label: Text(bacaSaja ? 'Lihat materi' : 'Kelola materi'),
              ),
              if (p != null) TextButton(onPressed: () => context.push(Rute.pertemuan(konteks.programId, id)), child: const Text('Lihat detail')),
            ],
          ),
          if (dekat && meet != null && aksesMeet(p, tautan, sekarang) == AksesMeet.tautanKosong)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s1),
              child: Text('Minta fasilitator kelas ini memasangnya.', style: tema.bodySmall),
            ),
        ],
      ),
    );

    // Tengah titik sejajar dengan baris judul fase, ikut membesar bersama teks.
    final tengah = Jarak.s3 + 2 + MediaQuery.textScalerOf(context).scale(10);
    const garis = ColoredBox(color: Warna.tinta100, child: SizedBox(width: 2));
    return Stack(
      children: [
        // Garis waktu menyambung titik baris ini dengan baris sebelum dan sesudahnya.
        if (!pertama) PositionedDirectional(start: 5, top: 0, height: tengah, child: garis),
        if (!terakhir) PositionedDirectional(start: 5, top: tengah, bottom: 0, child: garis),
        PositionedDirectional(
          start: 0,
          top: tengah - 6,
          child: _Titik(status: memuat ? null : status, ada: p != null),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: _kolomGaris),
          child: terakhir
              ? isi
              : DecoratedBox(
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Warna.garis)),
                  ),
                  child: isi,
                ),
        ),
      ],
    );
  }
}

/// Label status pertemuan dengan nada: berlangsung dan absen terbuka hijau, belum dijadwalkan kuning, terjadwal biru, selesai abu-abu.
class _LabelStatus extends StatelessWidget {
  const _LabelStatus(this.status);

  final StatusTampil status;

  @override
  Widget build(BuildContext context) => switch (status) {
    StatusTampil.berlangsung || StatusTampil.absenTerbuka => Label(status.label, nada: Nada.sukses),
    StatusTampil.belumDijadwalkan => Label(status.label, nada: Nada.peringatan),
    StatusTampil.terjadwal => Label(status.label, nada: Nada.info),
    StatusTampil.selesai => Label(status.label, warna: Warna.teksRedup),
  };
}

/// Titik garis waktu (hiasan; keadaannya sudah dibacakan lewat label status): selesai terisi tinta, berlangsung dan absen
/// terbuka terisi hijau, terjadwal berbingkai tinta, belum siap berbingkai pudar.
class _Titik extends StatelessWidget {
  const _Titik({required this.status, required this.ada});

  /// Null selama pertemuan memuat atau bila pertemuan belum dibuat.
  final StatusTampil? status;
  final bool ada;

  @override
  Widget build(BuildContext context) {
    final (isi, bingkai) = switch (status) {
      StatusTampil.selesai => (Warna.tinta600, Warna.tinta600),
      StatusTampil.berlangsung || StatusTampil.absenTerbuka => (Nada.sukses.ikon, Nada.sukses.ikon),
      StatusTampil.terjadwal => (Colors.white, Warna.tinta600),
      _ => (Colors.white, ada ? Warna.tinta300 : Warna.tinta200),
    };
    return ExcludeSemantics(
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: isi,
          shape: BoxShape.circle,
          border: Border.all(color: bingkai, width: 2),
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(ikon, size: 16, color: Warna.tinta500),
          ),
        ),
        const SizedBox(width: Jarak.s2),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}

class _KartuSoalSaya extends ConsumerWidget {
  const _KartuSoalSaya({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ringkasan = ref.watch(soalSayaTentorProvider(uid));
    final teks = ringkasan.when(
      loading: () => 'Memuat ringkasan soalmu...',
      error: (_, _) => 'Ringkasan soal belum bisa dimuat.',
      data: (h) {
        final total = h.values.fold<int>(0, (a, b) => a + b);
        if (total == 0) return 'Kamu belum menulis soal. Soal yang kamu ajukan ditinjau panitia sebelum masuk ke bank soal.';
        return [for (final s in StatusBank.values) '${h[s] ?? 0} ${s.label.toLowerCase()}'].join(' · ');
      },
    );
    return KartuBagian(
      judul: 'Soal saya',
      ikon: Icons.quiz_outlined,
      tautan: OutlinedButton.icon(onPressed: () => context.go(Rute.soalSaya), icon: const Icon(Icons.quiz_outlined), label: const Text('Buka Soal saya')),
      child: Text(teks),
    );
  }
}

class _KartuPanduan extends StatelessWidget {
  const _KartuPanduan({required this.program});

  final ProgramBimbel? program;

  @override
  Widget build(BuildContext context) {
    final panduan = program?.panduan(PeranProgram.tentor).trim() ?? '';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s1),
        childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        leading: const UbinIkon(Icons.menu_book_outlined),
        title: Text('Panduan tentor', style: Theme.of(context).textTheme.titleMedium),
        children: [panduan.isEmpty ? const Text('Panitia belum menulis panduan tentor untuk program ini.') : Konten(panduan)],
      ),
    );
  }
}

class _KartuPenjelasan extends StatelessWidget {
  const _KartuPenjelasan();

  static const _butir = <String>[
    'Tambahkan materi untuk tiap pertemuan: tautan, catatan, atau berkas (PDF, gambar, Word, PowerPoint, Excel; maksimal 20 MB).',
    'Ubah atau hapus materi yang kamu buat sendiri. Materi tentor lain hanya bisa kamu lihat.',
    'Tulis soal untuk bank soal lewat menu Soal saya, lalu ajukan agar ditinjau panitia.',
    'Jadwal, tautan rapat, dan rekaman diatur oleh panitia dan fasilitator.',
  ];

  // Terlipat di awal: tentor yang sudah paham tidak perlu menggulir melewatinya setiap kali.
  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('penjelasan-tentor'),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s1),
      childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: const UbinIkon(Icons.tips_and_updates_outlined),
      title: Text('Yang bisa kamu lakukan sebagai tentor', style: Theme.of(context).textTheme.titleMedium),
      children: [
        for (final (i, b) in _butir.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: i == _butir.length - 1 ? 0 : Jarak.s2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.check_circle_outline, size: 18, color: Nada.sukses.ikon),
                  ),
                ),
                const SizedBox(width: Jarak.s2),
                Expanded(child: Text(b)),
              ],
            ),
          ),
      ],
    ),
  );
}
