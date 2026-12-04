import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_alumni.dart';
import '../../../tema.dart';
import '../../../util/bimbel/saring_alumni.dart' show normalAlumni;
import '../../../util/bimbel/tautan_wa.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import '../../../widget/umum.dart';
import 'avatar_alumni.dart';

/// Satu kartu orang di direktori Konsultasi Jurusan: avatar, nama, label, jurusan dan kampus, serta tombol "Chat WhatsApp"
/// yang membuka wa.me dengan pesan pembuka (masih bisa diubah di WhatsApp sebelum dikirim). Nomor WhatsApp tidak pernah
/// ditampilkan sebagai teks; nomor yang tidak sah menyembunyikan tombolnya. Kartu konselor berlatar tinta muda dengan label
/// stabilo "Konselor jurusan".
///
/// [namaSaya], [peran], dan [judulProgram] mengisi pesan pembuka (lihat `pesanPembukaWa`).
class KartuAlumni extends ConsumerWidget {
  const KartuAlumni({super.key, required this.alumni, required this.namaSaya, required this.peran, required this.judulProgram});

  final Alumni alumni;
  final String namaSaya;

  /// Peran pengirim dalam huruf kecil, mis. "peserta"; "panitia" untuk admin tanpa keanggotaan.
  final String peran;
  final String judulProgram;

  /// "Jurusan · Prodi"; bagian kosong dilewati, prodi yang sama dengan jurusan tidak diulang.
  static String barisJurusan(Alumni a) {
    final j = a.jurusan.trim();
    final p = a.prodi.trim();
    return [j, if (normalAlumni(p) != normalAlumni(j)) p].where((s) => s.isNotEmpty).join(' · ');
  }

  /// "Fakultas, Kampus"; bagian kosong dilewati.
  static String barisKampus(Alumni a) => [a.fakultas.trim(), a.kampus.trim()].where((s) => s.isNotEmpty).join(', ');

  Uri? get _tautan => tautanWa(
    alumni.noWa,
    pesan: pesanPembukaWa(
      namaAlumni: alumni.nama,
      namaSaya: namaSaya,
      peran: peran,
      judulProgram: judulProgram,
      jurusan: alumni.jurusan,
      kampus: alumni.kampus,
    ),
  );

  Future<void> _chat(BuildContext context, WidgetRef ref, Uri tautan) async {
    var berhasil = false;
    try {
      berhasil = await ref.read(pembukaTautanProvider)(tautan.toString());
    } catch (_) {
      berhasil = false;
    }
    if (!berhasil && context.mounted) tampilkanPesan(context, 'WhatsApp tidak bisa dibuka. Coba lagi.', galat: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context).textTheme;
    final a = alumni;
    final nama = a.nama.trim().isEmpty ? 'Tanpa nama' : a.nama.trim();
    final jurusan = barisJurusan(a);
    final kampus = barisKampus(a);
    final tautan = _tautan;
    final sapaan = namaDepan(a.nama);

    final atas = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AvatarAlumni(nama: a.nama, fotoUrl: a.berfoto ? a.fotoUrl : null, ukuran: 56),
            const SizedBox(width: Jarak.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nama, style: tema.titleMedium),
                  if (a.konselor || a.label.trim().isNotEmpty) ...[
                    const SizedBox(height: Jarak.s1),
                    Wrap(
                      spacing: Jarak.s1,
                      runSpacing: Jarak.s1,
                      children: [
                        if (a.konselor) const Label('Konselor jurusan', nada: Nada.sorot, ikon: Icons.verified_outlined),
                        if (a.label.trim().isNotEmpty) Label(a.label.trim()),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (jurusan.isNotEmpty || kampus.isNotEmpty) const SizedBox(height: Jarak.s3),
        if (jurusan.isNotEmpty) _Info(ikon: Icons.menu_book_outlined, teks: jurusan),
        if (kampus.isNotEmpty) _Info(ikon: Icons.account_balance_outlined, teks: kampus),
      ],
    );

    final bawah = tautan == null
        ? Text('Nomor WhatsApp belum tersedia.', style: tema.bodySmall)
        : Align(
            alignment: AlignmentDirectional.centerStart,
            child: Tooltip(
              message: sapaan.isEmpty ? 'Buka WhatsApp dengan pesan pembuka' : 'Buka WhatsApp untuk chat dengan Kak $sapaan',
              child: FilledButton.tonalIcon(
                onPressed: () => _chat(context, ref, tautan),
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Chat WhatsApp'),
              ),
            ),
          );

    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: a.konselor ? Terpilih.latar : Colors.white,
          borderRadius: Sudut.rSedang,
          border: Border.all(color: a.konselor ? Warna.tinta200 : Warna.garis),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Jarak.s4),
          // spaceBetween: di baris kisi yang tingginya disamakan, tombol turun ke dasar kartu; di daftar satu kolom tidak berpengaruh.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              atas,
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s3),
                child: bawah,
              ),
            ],
          ),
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
