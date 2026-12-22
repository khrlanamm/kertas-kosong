import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/peringkat.dart' show labelKelas, labelNama;
import '../../../util/bimbel/validasi.dart' show namaTampil;
import '../../../util/waktu.dart';
import '../../umum.dart';
import 'komponen_umum.dart' show GalatSebaris;
import 'provider_bersama.dart';

/// Paling banyak baris kehadiran yang ditampilkan (sama dengan batas `limit` absen).
const int batasBarisKehadiran = 300;

/// Ringkasan jumlah hadir satu pertemuan: "12 hadir, 3 lintas kelas". Memuat daftar absen pertemuan itu saja.
class JumlahHadir extends ConsumerWidget {
  const JumlahHadir({super.key, required this.pid, required this.pertemuanId});

  final String pid;
  final String pertemuanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (pid: pid, pertemuanId: pertemuanId);
    final absen = ref.watch(absenPertemuanProvider(kunci));
    final gaya = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup);
    return absen.when(
      loading: () => Text('Memuat kehadiran...', style: gaya),
      error: (e, _) => GalatSebaris(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(absenPertemuanProvider(kunci))),
      data: (daftar) => Row(
        children: [
          const ExcludeSemantics(child: Icon(Icons.groups_outlined, size: 18, color: Warna.tinta700)),
          const SizedBox(width: Jarak.s2),
          Expanded(child: Text(teksJumlahHadir(daftar), style: gaya?.copyWith(fontWeight: FontWeight.w600, color: Warna.teks))),
        ],
      ),
    );
  }
}

/// "Belum ada yang hadir", "12 hadir", atau "12 hadir, 3 lintas kelas".
String teksJumlahHadir(List<Absen> daftar) {
  if (daftar.isEmpty) return 'Belum ada yang hadir';
  final lintas = daftar.where((a) => a.lintasKelas).length;
  return lintas == 0 ? '${daftar.length} hadir' : '${daftar.length} hadir, $lintas lintas kelas';
}

/// Daftar hadir satu pertemuan: nama tampil, kelas asal, penanda lintas kelas, dan waktu. Nama diambil dari skor semua
/// peserta (absen tidak menyimpan nama) dan dibentuk menurut `program.tampilNama`. Paling banyak [batasBarisKehadiran] baris.
class DaftarKehadiran extends ConsumerStatefulWidget {
  const DaftarKehadiran({super.key, required this.program, required this.pertemuanId, required this.uidSaya, this.mulai});

  final ProgramBimbel program;
  final String pertemuanId;

  /// Mulai pertemuan. Kehadiran yang dicatat di hari lain (WIB) ditulis dengan tanggalnya, bukan hanya jamnya.
  final DateTime? mulai;

  /// Baris milik akun ini diberi penanda "Kamu".
  final String uidSaya;

  @override
  ConsumerState<DaftarKehadiran> createState() => _DaftarKehadiranState();
}

class _DaftarKehadiranState extends ConsumerState<DaftarKehadiran> {
  /// Kumpulan uid tanpa nama yang sudah pernah memicu pembacaan ulang skor (mencegah putaran tanpa akhir).
  String _namaDicoba = '';

  /// Peserta yang baru absen pertama kali belum ada di skor yang dibaca saat halaman dibuka: baca ulang sekali per kumpulan.
  void _periksaNama(List<Absen> daftar, AsyncValue<List<Skor>> skor) {
    if (!skor.hasValue || skor.isLoading) return;
    final ada = {for (final s in skor.requireValue) s.uid};
    final hilang = [for (final a in daftar) if (!ada.contains(a.uid)) a.uid]..sort();
    final kunci = hilang.join(',');
    if (hilang.isEmpty || kunci == _namaDicoba) return;
    _namaDicoba = kunci;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(skorSemuaProvider(widget.program.id));
    });
  }

  @override
  Widget build(BuildContext context) {
    final program = widget.program;
    final pertemuanId = widget.pertemuanId;
    final mulai = widget.mulai;
    final uidSaya = widget.uidSaya;
    final kunci = (pid: program.id, pertemuanId: pertemuanId);
    final absen = ref.watch(absenPertemuanProvider(kunci));
    final skor = ref.watch(skorSemuaProvider(program.id));
    return absen.when(
      loading: () => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Memuat(pesan: 'Memuat kehadiran')),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(absenPertemuanProvider(kunci))),
      data: (daftar) {
        final redup = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup);
        if (daftar.isEmpty) {
          return Text('Belum ada yang hadir di pertemuan ini.', style: redup);
        }
        _periksaNama(daftar, skor);
        final nama = {for (final s in skor.value ?? const []) s.uid: s.nama};
        final urut = [...daftar]
          ..sort((a, b) {
            final c = (a.waktu?.millisecondsSinceEpoch ?? 0).compareTo(b.waktu?.millisecondsSinceEpoch ?? 0);
            return c != 0 ? c : a.uid.compareTo(b.uid);
          });
        final tampil = urut.take(batasBarisKehadiran).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(teksJumlahHadir(daftar), style: const TextStyle(fontWeight: FontWeight.w600)),
            if (skor.hasError)
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s1),
                child: Text('Nama peserta belum bisa dimuat.', style: redup),
              ),
            const SizedBox(height: Jarak.s2),
            for (var i = 0; i < tampil.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _BarisHadir(absen: tampil[i], nama: _namaTampil(nama[tampil[i].uid]), saya: tampil[i].uid == uidSaya, mulai: mulai),
            ],
            if (daftar.length > tampil.length)
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s2),
                child: Text('Menampilkan $batasBarisKehadiran dari ${daftar.length} yang hadir.', style: redup),
              ),
          ],
        );
      },
    );
  }

  String _namaTampil(String? nama) => labelNama(namaTampil(nama ?? '', widget.program.tampilNama.nilai));
}

class _BarisHadir extends StatelessWidget {
  const _BarisHadir({required this.absen, required this.nama, required this.saya, required this.mulai});

  final Absen absen;
  final String nama;
  final bool saya;
  final DateTime? mulai;

  @override
  Widget build(BuildContext context) {
    final waktu = absen.waktu;
    final hariLain = waktu != null && mulai != null && formatTanggal(waktu) != formatTanggal(mulai!);
    final redup = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 36),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(nama, style: TextStyle(fontWeight: saya ? FontWeight.w800 : FontWeight.w600, color: Warna.tinta950)),
                  if (saya) const Label('Kamu', nada: Nada.info),
                  Text(absen.kelasAsal.trim().isEmpty ? labelKelas('') : 'Kelas ${absen.kelasAsal.trim()}', style: redup),
                  if (absen.lintasKelas) const Label('Lintas kelas', nada: Nada.peringatan),
                ],
              ),
            ),
            if (waktu != null) ...[
              const SizedBox(width: Jarak.s2),
              Text(hariLain ? formatTanggalSingkat(waktu) : formatJam(waktu), style: redup?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ],
        ),
      ),
    );
  }
}
