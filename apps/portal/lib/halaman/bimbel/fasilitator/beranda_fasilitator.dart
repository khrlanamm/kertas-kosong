import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../data/bimbel/model_kelas.dart' show Meet, Pertemuan, StatusPertemuan;
import '../../../data/bimbel/model_program.dart' show Fase, PeranProgram, ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart' show dariWib, keWib;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kepala_halaman.dart';
import '../../../widget/konten.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../daftar/bagian_seminar.dart';
import '../../kabar/kartu_kabar_terbaru.dart';
import '../konsultasi/kartu_konsultasi.dart';
import 'kartu_pertemuan.dart';
import 'penyedia_fasilitator.dart' show slotDari;

/// Lebar mulai dari mana kartu pertemuan tampil dua kolom.
const double lebarDuaKolomBeranda = 760;

/// Urutan kartu beranda, empat kelompok: yang absennya terbuka atau yang hari ini dan belum selesai; yang selesai hari ini
/// (fasilitator masih memasang rekaman dan memeriksa kehadirannya); yang akan datang, dengan yang belum berjadwal terakhir; lalu
/// pertemuan hari-hari sebelumnya. Yang sudah selesai urut dari yang paling baru, yang lain menurut waktu mulai. Di ponsel satu
/// kartu setinggi layar: tanpa ini kelas yang sedang berlangsung berada di bawah kelas yang sudah selesai.
int urutPertemuanBeranda(Pertemuan a, Pertemuan b, DateTime sekarang) {
  final hariIni = dariWib(keWib(sekarang), const TimeOfDay(hour: 0, minute: 0));
  final besok = hariIni.add(const Duration(days: 1));
  int kelompok(Pertemuan p) {
    if (p.absenTerbuka(sekarang)) return 0;
    final mulai = p.mulai;
    if (mulai == null) return 2;
    final akhir = p.selesai ?? mulai;
    if (akhir.isBefore(hariIni)) return 3;
    if (!sekarang.isBefore(akhir)) return 1;
    return mulai.isBefore(besok) ? 0 : 2;
  }

  final (ka, kb) = (kelompok(a), kelompok(b));
  if (ka != kb) return ka.compareTo(kb);
  return ka.isEven ? _urutJadwal(a, b) : _urutJadwal(b, a);
}

/// Urut menurut waktu mulai (yang belum berjadwal terakhir), lalu id: fasilitator memeriksa pertemuan sesuai urutan harinya,
/// bukan urutan mapel.
int _urutJadwal(Pertemuan a, Pertemuan b) {
  final ma = a.mulai;
  final mb = b.mulai;
  if (ma != null && mb != null) {
    final c = ma.compareTo(mb);
    if (c != 0) return c;
  } else if (ma != null) {
    return -1;
  } else if (mb != null) {
    return 1;
  }
  return a.id.compareTo(b.id);
}

/// Beranda fasilitator: daftar periksa per pertemuan untuk slot milik fasilitator (satu mapel untuk semua kelas), difilter
/// per fase, dengan panduan fasilitator program di atasnya dan kartu kabar terbaru (bila ada) serta Konsultasi Jurusan (bila
/// dibuka) di bawahnya. Program selesai: hanya dibaca.
class BerandaFasilitator extends ConsumerStatefulWidget {
  const BerandaFasilitator({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  ConsumerState<BerandaFasilitator> createState() => _BerandaFasilitatorState();
}

class _BerandaFasilitatorState extends ConsumerState<BerandaFasilitator> {
  /// Fase yang dipilih pengguna; null = fase awal pilihan otomatis.
  int? _fasePilihan;

  /// Fase awal: fase yang sedang berjalan, selain itu fase pertama yang masih punya pertemuan belum selesai, selain itu terakhir.
  /// [daftar] tidak boleh kosong.
  static int _faseAwal(ProgramBimbel program, List<Pertemuan> daftar, DateTime sekarang) {
    final ada = {for (final p in daftar) p.fase};
    final berjalan = program.faseBerjalan(sekarang)?.no;
    if (berjalan != null && ada.contains(berjalan)) return berjalan;
    final urut = ada.toList()..sort();
    for (final f in urut) {
      if (daftar.any((p) => p.fase == f && p.status(sekarang) != StatusPertemuan.selesai)) return f;
    }
    return urut.last;
  }

  @override
  Widget build(BuildContext context) {
    final konteks = widget.konteks;
    final program = konteks.program;
    final pid = konteks.programId;
    if (program == null) {
      return const SingleChildScrollView(
        child: Lebar(
          maks: 760,
          child: Kosong(ikon: Icons.event_busy_outlined, judul: 'Program belum bisa dibaca', pesan: 'Program mungkin belum diterbitkan atau sedang dihapus. Hubungi panitia.'),
        ),
      );
    }

    final slotSaya = ref.watch(slotSayaProvider);
    final pertemuan = ref.watch(pertemuanProgramProvider(pid));
    final meet = ref.watch(meetProgramProvider(pid));
    // Jam menit: status pertemuan, fase berjalan, dan program berakhir tidak butuh detik. Detak per detik membangun ulang
    // semua kartu (masing-masing dengan dua pendengar) tiap detik.
    final sekarang = ref.watch(sekarangMenitProvider);

    if (slotSaya.hasError || pertemuan.hasError) {
      final e = slotSaya.error ?? pertemuan.error!;
      return PesanGalat(
        GalatBimbel.dari(e).pesan,
        ulangi: () {
          ref.invalidate(slotProgramProvider(pid));
          ref.invalidate(pertemuanProgramProvider(pid));
        },
      );
    }
    if (!slotSaya.hasValue || !pertemuan.hasValue) return const Memuat(pesan: 'Memuat pertemuan...');

    // Bukan ListView lazy: kartu paling banyak beberapa belas, dan semuanya harus selalu terbangun.
    return SingleChildScrollView(
      child: Lebar(
        maks: 960,
        child: _isi(context, program, slotSaya.requireValue, pertemuan.requireValue, meet, sekarang),
      ),
    );
  }

  Widget _isi(BuildContext context, ProgramBimbel program, List<Slot> slot, List<Pertemuan> semua, AsyncValue<List<Meet>> meet, DateTime sekarang) {
    final tema = Theme.of(context);
    final berakhir = program.sudahBerakhir(sekarang);
    final idSlot = {for (final s in slot) s.id};
    final saya = [for (final p in semua) if (idSlot.contains(slotDari(p))) p];
    final panduan = program.panduan(PeranProgram.fasilitator).trim();
    final peta = {for (final m in meet.value ?? const <Meet>[]) m.id: m};
    // Kabar terbaru dan Konsultasi Jurusan di akhir halaman: daftar periksa pertemuan tetap yang pertama terlihat.
    final belakang = <Widget>[
      const BagianSeminar(jarakAtas: Jarak.s6, spanduk: false),
      const KartuKabarTerbaru(jarakAtas: Jarak.s6),
      if (program.konsultasiTerbuka) ...[const SizedBox(height: Jarak.s6), const KartuKonsultasi()],
    ];

    // Judul memakai nama program seperti beranda tentor; ringkasan slot di baris sendiri di bawahnya.
    final adaJudul = program.judul.trim().isNotEmpty;
    final ringkasan = slot.isEmpty ? null : _ringkasSlot(program, slot);
    final depan = <Widget>[
      KepalaHalaman(
        judul: adaJudul ? program.judul : 'Beranda fasilitator',
        keterangan: adaJudul ? 'Beranda fasilitator' : ringkasan,
        jarakBawah: adaJudul && ringkasan != null ? Jarak.s1 : Jarak.s5,
      ),
      if (adaJudul && ringkasan != null) ...[
        Text(ringkasan, style: tema.textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
        const SizedBox(height: Jarak.s5),
      ],
      // Absen seminar yang sedang dibuka selalu paling atas.
      const BagianSeminar.spanduk(jarakBawah: Jarak.s5),
      if (berakhir) ...[
        const Spanduk(labelIkon: 'Pemberitahuan', ikon: Icons.lock_outline, pesan: 'Program ini sudah selesai. Kamu hanya bisa melihat datanya.'),
        const SizedBox(height: Jarak.s3),
      ],
      if (!berakhir && meet.hasError) ...[
        Spanduk(
          labelIkon: 'Pemberitahuan',
          nada: Nada.peringatan,
          ikon: Icons.link_off,
          pesan: 'Tautan Meet belum bisa dimuat, jadi statusnya mungkin tampil "belum dipasang".',
          aksi: TextButton(onPressed: () => ref.invalidate(meetProgramProvider(program.id)), child: const Text('Coba lagi')),
        ),
        const SizedBox(height: Jarak.s3),
      ],
      if (panduan.isNotEmpty) ...[
        Card(
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s1),
            leading: const UbinIkon(Icons.menu_book_outlined),
            title: Text('Panduan fasilitator', style: tema.textTheme.titleMedium),
            childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Konten(panduan)],
          ),
        ),
        const SizedBox(height: Jarak.s5),
      ],
    ];

    if (saya.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...depan,
          Kosong(
            ikon: Icons.groups_outlined,
            judul: slot.isEmpty ? 'Kamu belum ditempatkan di kelas' : 'Belum ada pertemuan',
            pesan: slot.isEmpty
                ? 'Panitia akan menempatkanmu di kelas dan mapel tertentu. Setelah itu pertemuannya tampil di sini.'
                : 'Pertemuan kelasmu belum dibuat oleh panitia. Coba lagi nanti.',
          ),
          ...belakang,
        ],
      );
    }

    final fase = {for (final p in saya) p.fase}.toList()..sort();
    final terpilih = fase.contains(_fasePilihan) ? _fasePilihan! : _faseAwal(program, saya, sekarang);
    final tampil = [for (final p in saya) if (p.fase == terpilih) p]..sort((a, b) => urutPertemuanBeranda(a, b, sekarang));
    final uid = widget.konteks.keanggotaan.uid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...depan,
        Text('Fase', style: tema.textTheme.titleSmall),
        const SizedBox(height: Jarak.s2),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            for (final f in fase)
              ChoiceChip(
                label: Text(_labelFase(program, f)),
                selected: f == terpilih,
                onSelected: (_) => setState(() => _fasePilihan = f),
              ),
          ],
        ),
        const SizedBox(height: Jarak.s5),
        LayoutBuilder(
          builder: (context, box) {
            final dua = box.maxWidth >= lebarDuaKolomBeranda;
            final lebar = dua ? (box.maxWidth - Jarak.s4) / 2 : box.maxWidth;
            return Wrap(
              spacing: Jarak.s4,
              runSpacing: Jarak.s4,
              children: [
                for (final p in tampil)
                  SizedBox(
                    key: ValueKey(p.id),
                    width: lebar,
                    child: KartuPertemuan(program: program, pertemuan: p, meet: peta[p.id], meetSiap: meet.hasValue, uid: uid, sekarang: sekarang, bacaSaja: berakhir),
                  ),
              ],
            );
          },
        ),
        ...belakang,
      ],
    );
  }

  static String _labelFase(ProgramBimbel program, int no) => Fase.label(no, program.faseNomor(no)?.nama ?? '');

  /// "Kamu memegang Matematika di kelas A dan B."
  static String _ringkasSlot(ProgramBimbel program, List<Slot> slot) {
    final mapel = {for (final s in slot) program.namaMapel(s.mapel)}.toList();
    final kelas = {for (final s in slot) s.kelas}.toList()..sort();
    return 'Kamu memegang ${_gabung(mapel)} di kelas ${_gabung(kelas)}.';
  }

  static String _gabung(List<String> isi) => switch (isi.length) {
    0 => '-',
    1 => isi.first,
    _ => '${isi.sublist(0, isi.length - 1).join(', ')} dan ${isi.last}',
  };
}
