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
    return absen.when(
      loading: () => const Text('Memuat kehadiran...', style: TextStyle(color: Colors.black87)),
      error: (e, _) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(GalatBimbel.dari(e).pesan, style: const TextStyle(color: Warna.salah)),
          TextButton(onPressed: () => ref.invalidate(absenPertemuanProvider(kunci)), child: const Text('Coba lagi')),
        ],
      ),
      data: (daftar) => Text(teksJumlahHadir(daftar), style: const TextStyle(color: Colors.black87)),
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
class DaftarKehadiran extends ConsumerWidget {
  const DaftarKehadiran({super.key, required this.program, required this.pertemuanId, required this.uidSaya});

  final ProgramBimbel program;
  final String pertemuanId;

  /// Baris milik akun ini diberi penanda "Kamu".
  final String uidSaya;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (pid: program.id, pertemuanId: pertemuanId);
    final absen = ref.watch(absenPertemuanProvider(kunci));
    final skor = ref.watch(skorSemuaProvider(program.id));
    return absen.when(
      loading: () => const Padding(padding: EdgeInsets.all(16), child: Memuat(pesan: 'Memuat kehadiran')),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(absenPertemuanProvider(kunci))),
      data: (daftar) {
        if (daftar.isEmpty) {
          return const Text('Belum ada yang hadir di pertemuan ini.', style: TextStyle(color: Colors.black87));
        }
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
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Nama peserta belum bisa dimuat.', style: TextStyle(color: Colors.black87)),
              ),
            const SizedBox(height: 8),
            for (final a in tampil) _BarisHadir(absen: a, nama: _namaTampil(nama[a.uid]), saya: a.uid == uidSaya),
            if (daftar.length > tampil.length)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Menampilkan $batasBarisKehadiran dari ${daftar.length} yang hadir.', style: const TextStyle(color: Colors.black87)),
              ),
          ],
        );
      },
    );
  }

  String _namaTampil(String? nama) => labelNama(namaTampil(nama ?? '', program.tampilNama.nilai));
}

class _BarisHadir extends StatelessWidget {
  const _BarisHadir({required this.absen, required this.nama, required this.saya});

  final Absen absen;
  final String nama;
  final bool saya;

  @override
  Widget build(BuildContext context) {
    final waktu = absen.waktu;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 36),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(nama, style: TextStyle(fontWeight: saya ? FontWeight.w800 : FontWeight.w600)),
                  if (saya) const Label('Kamu', warna: Warna.tintaTua),
                  Text(absen.kelasAsal.trim().isEmpty ? labelKelas('') : 'Kelas ${absen.kelasAsal.trim()}', style: const TextStyle(color: Colors.black87)),
                  if (absen.lintasKelas) const Label('Lintas kelas', warna: Warna.raguTeks),
                ],
              ),
            ),
            if (waktu != null) ...[
              const SizedBox(width: 8),
              Text(formatJam(waktu), style: const TextStyle(color: Colors.black87)),
            ],
          ],
        ),
      ),
    );
  }
}
