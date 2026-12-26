import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../tema.dart';
import '../../../../util/waktu.dart';
import '../../../../widget/umum.dart';
import 'chip_status.dart';
import 'saring.dart';

/// Satu baris daftar pendaftar: kotak pilih, nama, sekolah atau kampus, status, kelas, dan waktu daftar. Mengetuk baris
/// membuka panel detail.
class BarisPendaftar extends StatelessWidget {
  const BarisPendaftar({super.key, required this.pendaftar, required this.dipilih, required this.padaPilih, required this.padaBuka, this.bisaPilih = true, this.tampilKelas = true});

  final PendaftarProgram pendaftar;
  final bool dipilih;
  final VoidCallback padaPilih;
  final VoidCallback padaBuka;
  final bool bisaPilih;

  /// Tampilkan kelas bimbel (hanya peserta program bimbel).
  final bool tampilKelas;

  @override
  Widget build(BuildContext context) {
    final d = pendaftar;
    final sub = [sekolahAtauKampus(d), kotaPendaftar(d)].where((x) => x.isNotEmpty).join(' · ');
    // Baris terpilih ditandai tiga cara: kotak centang, latar tinta muda, dan garis tepi tinta.
    return Card(
      margin: const EdgeInsets.only(bottom: Jarak.s2),
      clipBehavior: Clip.antiAlias,
      color: dipilih ? Terpilih.latar : null,
      shape: dipilih ? Terpilih.bentuk : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: 'Pilih ${d.nama}',
            checked: dipilih,
            enabled: bisaPilih,
            child: InkWell(
              key: ValueKey('pilih-${d.uid}'),
              onTap: bisaPilih ? padaPilih : null,
              child: SizedBox(
                width: 56,
                height: 56,
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: Center(child: Checkbox(value: dipilih, onChanged: bisaPilih ? (_) {} : null)),
                  ),
                ),
              ),
            ),
          ),
          // Tombolnya di samping kotak centang, bukan memuatnya: isi tombol tidak dibacakan sebagai kendali sendiri.
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              child: InkWell(
                onTap: padaBuka,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: Jarak.s3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.nama.isEmpty ? '(tanpa nama)' : d.nama, style: Theme.of(context).textTheme.titleSmall),
                            if (sub.isNotEmpty) Text(sub, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
                            const SizedBox(height: Jarak.s2),
                            Wrap(
                              spacing: Jarak.s2,
                              runSpacing: Jarak.s1,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ChipStatusPendaftar(d.status),
                                if (tampilKelas && d.kelas != null) Label('Kelas ${d.kelas}', warna: Warna.tintaTua),
                                if (tampilKelas && d.kelas == null && d.status == StatusPendaftar.diterima) const Label('Belum dibagi', nada: Nada.peringatan),
                                if (d.dibuat != null) Text(formatTanggalSingkat(d.dibuat!), style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: Jarak.s4, right: Jarak.s3, left: Jarak.s1),
                      child: ExcludeSemantics(child: Icon(Icons.chevron_right, color: Warna.teksRedup)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
