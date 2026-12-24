import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/bimbel/model_sertifikat.dart';
import '../../../data/bimbel/providers_sertifikat.dart';
import '../../../konfigurasi.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/sertifikat.dart';
import '../../../util/waktu.dart' show formatTanggal;
import '../../../widget/merek.dart';
import '../../../widget/umum.dart';

/// Pembuka situs komunitas dari halaman verifikasi: di tab yang sama, karena halaman ini dibuka dari QR dan tombolnya
/// berarti "kembali ke halaman utama" (A-178). Diganti di tes.
final pembukaSitusProvider = Provider<Future<bool> Function(String url)>(
  (ref) =>
      (url) => launchUrl(Uri.parse(url), webOnlyWindowName: '_self'),
);

/// Halaman verifikasi dokumen publik (`/v` dan `/v/:kode`, kontrak 4.22): sertifikat dan surat resmi (A-178). Dibuka dari
/// QR yang tercetak di sertifikat atau surat, jadi tidak memerlukan akun: tanpa menu akun, lonceng, atau popup kabar, dan router tidak pernah mengalihkannya. Isinya
/// hanya data publik `verifikasi/{kode}` (tanpa alasan pencabutan). Kode yang diketik dinormalkan seperti di server.
class HalamanVerifikasi extends ConsumerWidget {
  const HalamanVerifikasi({super.key, this.kode});

  /// Kode dari alamat (boleh berstrip atau huruf kecil); null = minta kode.
  final String? kode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mentah = kode;
    final normal = mentah == null ? null : normalkanKodeSertifikat(mentah);
    final Widget isi;
    if (mentah == null) {
      isi = const _FormKode(pesan: 'Ketik kode yang tercetak di sertifikat atau surat, atau pindai QR-nya dengan kamera ponsel.');
    } else if (normal == null) {
      isi = _FormKode(key: ValueKey('tidak-sah-$mentah'), awal: mentah, galatAwal: _pesanKodeTidakSah);
    } else {
      isi = ref
          .watch(verifikasiProvider(normal))
          .when(
            loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: Jarak.s10), child: Memuat(pesan: 'Memeriksa dokumen...')),
            error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(verifikasiProvider(normal))),
            data: (v) => v == null ? _TidakDitemukan(kode: normal) : _HasilVerifikasi(data: v),
          );
    }
    return Scaffold(
      backgroundColor: Warna.kertas,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Lebar(
            maks: 600,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Halaman publik tanpa akun: merek membuka situs komunitas, bukan beranda portal.
                Align(
                  alignment: Alignment.centerLeft,
                  child: MerekTautan(
                    ukuran: 40,
                    keterangan: 'Buka situs Kertas Kosong',
                    labelSemantik: 'Komunitas Kertas Kosong, buka situs',
                    padaKetuk: () => _bukaSitus(context, ref),
                  ),
                ),
                const SizedBox(height: Jarak.s6),
                Semantics(header: true, child: Text('Verifikasi dokumen', style: Theme.of(context).textTheme.headlineSmall)),
                const SizedBox(height: Jarak.s4),
                isi,
                const SizedBox(height: Jarak.s6),
                Text(
                  'Halaman ini membaca data sertifikat dan surat langsung dari Portal Komunitas Kertas Kosong. Siapa pun yang '
                  'memegang kodenya bisa memeriksanya tanpa masuk akun.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup),
                ),
                const SizedBox(height: Jarak.s4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => _bukaSitus(context, ref),
                    icon: const Icon(Icons.home_outlined),
                    label: const Text('Ke halaman utama kertaskosong.id'),
                  ),
                ),
                const SizedBox(height: Jarak.s6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _bukaSitus(BuildContext context, WidgetRef ref) async {
  try {
    await ref.read(pembukaSitusProvider)(Konfigurasi.urlWebsite);
  } catch (_) {
    if (context.mounted) tampilkanPesan(context, 'Situs tidak bisa dibuka. Coba lagi.', galat: true);
  }
}

const String _pesanKodeTidakSah = 'Kode terdiri dari 12 huruf dan angka, misalnya 7K3M-9QX2-HC5V.';

/// Kolom kode dengan tombol **Periksa**.
class _FormKode extends StatefulWidget {
  const _FormKode({super.key, this.awal = '', this.galatAwal, this.pesan});

  final String awal;
  final String? galatAwal;
  final String? pesan;

  @override
  State<_FormKode> createState() => _FormKodeState();
}

class _FormKodeState extends State<_FormKode> {
  late final TextEditingController _kode = TextEditingController(text: widget.awal);
  late String? _galat = widget.galatAwal;

  @override
  void dispose() {
    _kode.dispose();
    super.dispose();
  }

  void _periksa() {
    final k = normalkanKodeSertifikat(_kode.text);
    if (k == null) {
      setState(() => _galat = _pesanKodeTidakSah);
      return;
    }
    context.go(Rute.verifikasiKode(formatKodeSertifikat(k)));
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Jarak.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.pesan != null) ...[Text(widget.pesan!), const SizedBox(height: Jarak.s4)],
          // Simpul sendiri supaya penjelasan di atasnya tidak ikut dibacakan sebagai nama kolom.
          Semantics(
            container: true,
            child: TextField(
              controller: _kode,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _periksa(),
              decoration: InputDecoration(labelText: 'Kode dokumen', hintText: 'XXXX-XXXX-XXXX', errorText: _galat, errorMaxLines: 3),
            ),
          ),
          const SizedBox(height: Jarak.s4),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(onPressed: _periksa, icon: const Icon(Icons.search), label: const Text('Periksa')),
          ),
        ],
      ),
    ),
  );
}

/// Kotak status di atas rincian: ikon, judul, dan satu kalimat, dengan nada sukses, bahaya, atau peringatan.
class _KotakStatus extends StatelessWidget {
  const _KotakStatus({required this.nada, required this.ikon, required this.judul, required this.pesan});

  final Nada nada;
  final IconData ikon;
  final String judul;
  final String pesan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(Jarak.s5),
        decoration: BoxDecoration(color: nada.latar, borderRadius: Sudut.rSedang, border: Border.all(color: nada.garis)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(ikon, size: 32, color: nada.ikon)),
            const SizedBox(width: Jarak.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: tema.titleLarge?.copyWith(color: nada.teks, fontWeight: FontWeight.w800)),
                  const SizedBox(height: Jarak.s1),
                  Text(pesan, style: tema.bodyMedium?.copyWith(color: nada.teks)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HasilVerifikasi extends StatelessWidget {
  const _HasilVerifikasi({required this.data});

  final Verifikasi data;

  @override
  Widget build(BuildContext context) {
    final v = data;
    final dicabut = v.dicabutPada;
    final baris = v.surat
        ? <(String, String)>[
            ('Nomor surat', v.nomor),
            ('Tanggal surat', tanggalTerbitPanjang(v.terbit)),
            ('Jenis surat', v.peranLabel),
            ('Hal', v.keterangan),
            ('Ditujukan kepada', v.nama),
            if (v.lampiran.isNotEmpty) ('Lampiran', v.lampiran),
            ('Penanda tangan', v.penandaTangan),
            ('Kegiatan', v.judulProgram),
            if (!v.sah && dicabut != null) ('Dicabut pada', formatTanggal(dicabut)),
            ('Kode', formatKodeSertifikat(v.kode)),
          ]
        : <(String, String)>[
      ('Nomor', v.nomor),
      ('Nama', v.nama),
      ('Peran', v.peranLabel),
      ('Program', v.judulProgram),
      if (v.periode.isNotEmpty) ('Periode', v.periode),
      if (v.keterangan.isNotEmpty) ('Keterangan', v.keterangan),
      ('Tanggal terbit', tanggalTerbitPanjang(v.terbit)),
      if (!v.sah && dicabut != null) ('Dicabut pada', formatTanggal(dicabut)),
      ('Kode', formatKodeSertifikat(v.kode)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (v.surat && v.sah)
          const _KotakStatus(
            nada: Nada.sukses,
            ikon: Icons.verified_outlined,
            judul: 'Surat sah',
            pesan: 'Surat ini diterbitkan Komunitas Kertas Kosong dan tercatat di portal.',
          )
        else if (v.surat)
          const _KotakStatus(
            nada: Nada.bahaya,
            ikon: Icons.cancel_outlined,
            judul: 'Surat dicabut',
            pesan: 'Surat ini sudah dicabut komunitas dan tidak berlaku lagi.',
          )
        else if (v.sah)
          const _KotakStatus(
            nada: Nada.sukses,
            ikon: Icons.verified_outlined,
            judul: 'Sertifikat sah',
            pesan: 'Sertifikat ini diterbitkan Komunitas Kertas Kosong dan tercatat di portal.',
          )
        else
          const _KotakStatus(
            nada: Nada.bahaya,
            ikon: Icons.cancel_outlined,
            judul: 'Sertifikat dicabut',
            pesan: 'Sertifikat ini sudah dicabut panitia dan tidak berlaku lagi.',
          ),
        const SizedBox(height: Jarak.s4),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Jarak.s5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (label, isi) in baris) _BarisRincian(label: label, isi: isi),
              ],
            ),
          ),
        ),
        const SizedBox(height: Jarak.s4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go(Rute.verifikasi),
            icon: const Icon(Icons.search),
            label: const Text('Periksa kode lain'),
          ),
        ),
      ],
    );
  }
}

/// Satu baris label dan isi; label di atas isi supaya tetap muat di ponsel dan teks besar.
class _BarisRincian extends StatelessWidget {
  const _BarisRincian({required this.label, required this.isi});

  final String label;
  final String isi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final teks = isi.isEmpty ? '-' : isi;
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s3),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: tema.labelMedium?.copyWith(color: Warna.teksRedup)),
            const SizedBox(height: 2),
            // Tanpa semanticsLabel pembaca layar hanya mendengar labelnya, tidak tahu sertifikat ini milik siapa.
            SelectableText(teks, semanticsLabel: teks, style: tema.bodyLarge?.copyWith(color: Warna.tinta900, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _TidakDitemukan extends StatelessWidget {
  const _TidakDitemukan({required this.kode});

  final String kode;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _KotakStatus(
        nada: Nada.peringatan,
        ikon: Icons.help_outline,
        judul: 'Dokumen tidak ditemukan',
        pesan: 'Kode ${formatKodeSertifikat(kode)} tidak tercatat di portal. Periksa lagi kode di sertifikat atau surat, atau hubungi panitia yang menerbitkannya.',
      ),
      const SizedBox(height: Jarak.s4),
      _FormKode(key: ValueKey('form-$kode'), awal: formatKodeSertifikat(kode)),
    ],
  );
}
