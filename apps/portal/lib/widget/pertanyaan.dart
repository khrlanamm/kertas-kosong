import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/bimbel/model_kabar.dart' show OpsiKabar;
import '../tema.dart';
import 'bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import 'gambar_jaringan.dart';
import 'konten.dart' show KebijakanKonten;

// Potongan formulir bergaya Google Form, dipakai formulir kabar dan formulir pendaftaran program. Semuanya tanpa keadaan
// sendiri: jawaban dan galat disimpan pemakainya.

/// Pertanyaan pilihan memakai daftar tarik (bukan tombol radio) bila opsinya sebanyak ini atau lebih, di formulir
/// pendaftaran.
const int ambangDaftarPilihan = 5;

/// Kepala satu pertanyaan (label dengan tanda wajib, lalu [keterangan]) di atas isiannya.
class BlokPertanyaan extends StatelessWidget {
  const BlokPertanyaan({super.key, required this.label, required this.wajib, this.keterangan, this.salah = false, required this.child});

  final String label;
  final bool wajib;
  final Widget? keterangan;

  /// Isiannya perlu diperbaiki: labelnya merah dengan ikon galat. Pesan galatnya ada di bawah isian, yang bisa di luar layar.
  final bool salah;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gaya = Theme.of(context).textTheme.titleSmall;
    // Spasi yang tidak bisa dipisah: bintangnya tidak pernah turun sendirian ke baris baru.
    final judul = Text(wajib ? '$label\u00A0*' : label, style: salah ? gaya?.copyWith(color: Warna.salah) : gaya);
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (salah)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ExcludeSemantics(child: Icon(Icons.error_outline, size: 18, color: Warna.salah)),
                const SizedBox(width: Jarak.s1),
                Expanded(child: judul),
              ],
            )
          else
            judul,
          if (keterangan != null) Padding(padding: const EdgeInsets.only(top: 2), child: keterangan),
          const SizedBox(height: Jarak.s2),
          child,
        ],
      ),
    );
  }
}

/// Pesan galat di bawah isian; tidak memakan tempat bila [galat] null.
class GalatPertanyaan extends StatelessWidget {
  const GalatPertanyaan(this.galat, {super.key});

  final String? galat;

  @override
  Widget build(BuildContext context) => galat == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: Jarak.s1),
          child: Text(galat!, style: const TextStyle(color: Warna.salah)),
        );
}

/// Jawaban teks dengan batas [maks] karakter. Batas di atas [lipat] membuka kolom tinggi sejak awal.
class IsianTeks extends StatelessWidget {
  const IsianTeks({super.key, required this.controller, required this.maks, required this.lipat, this.aktif = true, this.galat, required this.onChanged});

  final TextEditingController? controller;
  final int maks;
  final int lipat;
  final bool aktif;
  final String? galat;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: aktif,
    maxLength: maks,
    minLines: maks > lipat ? 3 : 1,
    maxLines: maks > lipat ? 8 : 3,
    decoration: InputDecoration(hintText: 'Jawabanmu', errorText: galat, errorMaxLines: 3),
    onChanged: onChanged,
  );
}

/// Pilihan satu jawaban. Tombol radio, atau daftar tarik bila [ambangDaftar] diisi dan opsinya mencapai angka itu.
/// Pertanyaan yang tidak [wajib] bisa dikosongkan lagi.
class IsianSatuPilihan extends StatelessWidget {
  const IsianSatuPilihan({
    super.key,
    required this.opsi,
    required this.dipilih,
    required this.wajib,
    this.aktif = true,
    this.galat,
    required this.onPilih,
    this.ambangDaftar,
  });

  final List<OpsiKabar> opsi;
  final String? dipilih;
  final bool wajib;
  final bool aktif;
  final String? galat;

  /// Null = pilihan dikosongkan.
  final ValueChanged<String?> onPilih;
  final int? ambangDaftar;

  @override
  Widget build(BuildContext context) {
    final daftar = ambangDaftar != null && opsi.length >= ambangDaftar!;
    final nilai = opsi.any((o) => o.id == dipilih) ? dipilih : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (daftar)
          DropdownButtonFormField<String>(
            // Kunci ikut nilai supaya "Kosongkan pilihan" juga mengosongkan kolomnya.
            key: ValueKey('daftar-${nilai ?? ''}'),
            initialValue: nilai,
            style: Theme.of(context).textTheme.bodyLarge,
            isExpanded: true,
            menuMaxHeight: 360,
            itemHeight: null,
            decoration: const InputDecoration(hintText: 'Pilih jawaban'),
            selectedItemBuilder: (context) => [for (final o in opsi) Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis)],
            items: [for (final o in opsi) DropdownMenuItem(value: o.id, child: Padding(padding: const EdgeInsets.symmetric(vertical: Jarak.s2), child: Text(o.label)))],
            onChanged: aktif ? onPilih : null,
          )
        else
          RadioGroup<String>(
            groupValue: nilai,
            onChanged: (v) {
              if (aktif) onPilih(v);
            },
            child: Column(
              children: [
                for (final o in opsi) RadioListTile<String>(value: o.id, enabled: aktif, title: Text(o.label), contentPadding: EdgeInsets.zero),
              ],
            ),
          ),
        if (!wajib && nilai != null && aktif)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => onPilih(null), child: const Text('Kosongkan pilihan')),
          ),
        GalatPertanyaan(galat),
      ],
    );
  }
}

/// Pilihan Skala 1-5 (`opsiSkala5`): lima angka sebaris dengan label kedua ujungnya. Radio biasa memakan lima baris per pertanyaan,
/// jadi satu survei bisa lima layar ponsel.
class IsianSkala5 extends StatelessWidget {
  const IsianSkala5({super.key, required this.opsi, required this.dipilih, required this.wajib, this.aktif = true, this.galat, required this.onPilih});

  final List<OpsiKabar> opsi;
  final String? dipilih;
  final bool wajib;
  final bool aktif;
  final String? galat;

  /// Null = pilihan dikosongkan.
  final ValueChanged<String?> onPilih;

  /// Label opsi ke-[nomor] tanpa nomornya sendiri di depan; angkanya sudah tampil di tombol. Label boleh diubah admin, jadi angka
  /// yang menjadi isinya ("1-2 jam", "1.5 jam") tetap utuh.
  static String _tanpaAngka(OpsiKabar o, int nomor) => o.label.replaceFirst(RegExp('^\\s*$nomor\\s*[-–.:)](?!\\s*\\d)\\s*'), '');

  @override
  Widget build(BuildContext context) {
    final terpilih = opsi.where((o) => o.id == dipilih).firstOrNull;
    final kecil = Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<String>(
          segments: [for (final (i, o) in opsi.indexed) ButtonSegment(value: o.id, label: Text('${i + 1}', semanticsLabel: o.label))],
          selected: {?terpilih?.id},
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Jarak.s1))),
          onSelectionChanged: aktif
              ? (v) {
                  if (v.isNotEmpty || !wajib) onPilih(v.firstOrNull);
                }
              : null,
        ),
        const SizedBox(height: Jarak.s1),
        ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(_tanpaAngka(opsi.first, 1), style: kecil)),
              const SizedBox(width: Jarak.s2),
              Expanded(child: Text(_tanpaAngka(opsi.last, opsi.length), style: kecil, textAlign: TextAlign.end)),
            ],
          ),
        ),
        if (terpilih != null)
          Padding(
            padding: const EdgeInsets.only(top: Jarak.s1),
            child: Text('Pilihanmu: ${terpilih.label}'),
          ),
        if (!wajib && terpilih != null && aktif)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => onPilih(null), child: const Text('Kosongkan pilihan')),
          ),
        GalatPertanyaan(galat),
      ],
    );
  }
}

/// Pilihan lebih dari satu jawaban (kotak centang).
class IsianBanyakPilihan extends StatelessWidget {
  const IsianBanyakPilihan({super.key, required this.opsi, required this.dipilih, this.aktif = true, this.galat, required this.onUbah});

  final List<OpsiKabar> opsi;
  final List<String> dipilih;
  final bool aktif;
  final String? galat;
  final void Function(String opsi, bool pilih) onUbah;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Boleh pilih lebih dari satu.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup)),
      for (final o in opsi)
        CheckboxListTile(
          value: dipilih.contains(o.id),
          enabled: aktif,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(o.label),
          onChanged: (v) => onUbah(o.id, v ?? false),
        ),
      GalatPertanyaan(galat),
    ],
  );
}

/// Jawaban berupa satu unggahan: [keterangan] keadaan berkasnya, tombol memilih, dan pratinjau bila ada.
class IsianUnggah extends StatelessWidget {
  const IsianUnggah({
    super.key,
    required this.keterangan,
    required this.ada,
    this.aktif = true,
    this.memproses = false,
    this.catatan,
    this.galat,
    required this.onPilih,
    this.labelPilih = 'Pilih berkas',
    this.labelGanti = 'Ganti berkas',
    this.ikon = Icons.upload_file,
    this.pratinjau,
    this.onBatal,
  });

  final String keterangan;

  /// Sudah ada berkas (baru dipilih atau tersimpan).
  final bool ada;
  final bool aktif;
  final bool memproses;

  /// Kabar tentang pilihan terakhir yang bukan galat, mis. pengganti yang ditolak selagi berkas sebelumnya tetap dipakai.
  final String? catatan;
  final String? galat;
  final VoidCallback onPilih;
  final String labelPilih;
  final String labelGanti;
  final IconData ikon;
  final Widget? pratinjau;

  /// Batalkan berkas yang baru dipilih, atau hilangkan [catatan]; null bila tidak ada yang bisa dibatalkan.
  final VoidCallback? onBatal;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(keterangan, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup)),
      if (catatan != null)
        Padding(
          padding: const EdgeInsets.only(top: Jarak.s1),
          child: Semantics(liveRegion: true, child: Text(catatan!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teks))),
        ),
      const SizedBox(height: Jarak.s2),
      if (pratinjau != null) ...[Align(alignment: Alignment.centerLeft, child: pratinjau), const SizedBox(height: Jarak.s2)],
      Wrap(
        spacing: Jarak.s2,
        runSpacing: Jarak.s2,
        children: [
          OutlinedButton.icon(
            onPressed: aktif && !memproses ? onPilih : null,
            icon: memproses ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(ikon),
            label: Text(memproses ? 'Memproses' : (ada ? labelGanti : labelPilih)),
          ),
          if (onBatal != null) TextButton(onPressed: aktif ? onBatal : null, child: const Text('Batal pilih')),
        ],
      ),
      GalatPertanyaan(galat),
    ],
  );
}

final RegExp _alamatWeb = RegExp(r'(?:https?://|www\.)[^\s<>"]+', caseSensitive: false);
final RegExp _tandaBacaAkhir = RegExp(r'[.,;:!?)\]}]+$');

/// Karakter sebelum `www.` yang menandakan `www.` itu bagian dari kata, email, atau alamat lain.
final RegExp _menempel = RegExp(r'[A-Za-z0-9@/._-]');

/// Teks biasa banyak baris dengan alamat web (`https://`, `http://`, `www.`) yang bisa diketuk. Yang dibuka selalu bentuk
/// https-nya, dan hanya bila lolos [KebijakanKonten.tautanAman] (bukan alamat IP dan sejenisnya); lainnya tampil sebagai teks.
class TeksBertautan extends ConsumerStatefulWidget {
  const TeksBertautan(this.teks, {super.key, this.style});

  final String teks;
  final TextStyle? style;

  @override
  ConsumerState<TeksBertautan> createState() => _TeksBertautanState();
}

class _TeksBertautanState extends ConsumerState<TeksBertautan> {
  final List<TapGestureRecognizer> _pengenal = [];

  void _buang() {
    for (final p in _pengenal) {
      p.dispose();
    }
    _pengenal.clear();
  }

  @override
  void dispose() {
    _buang();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _buang();
    final teks = widget.teks;
    final warna = Theme.of(context).colorScheme.primary;
    final potongan = <InlineSpan>[];
    var awal = 0;
    for (final m in _alamatWeb.allMatches(teks)) {
      // Titik atau kurung penutup di akhir kalimat bukan bagian alamat.
      final alamat = m[0]!.replaceFirst(_tandaBacaAkhir, '');
      // Diperiksa di sini, bukan dengan lookbehind: Safari lama tidak mengenalnya.
      if (alamat.toLowerCase().startsWith('www.') && m.start > 0 && _menempel.hasMatch(teks[m.start - 1])) continue;
      final tujuan = KebijakanKonten.keHttps(alamat);
      if (KebijakanKonten.tautanAman(tujuan) == null) continue;
      final pengenal = TapGestureRecognizer()..onTap = () => ref.read(pembukaTautanProvider)(tujuan);
      _pengenal.add(pengenal);
      potongan
        ..add(TextSpan(text: teks.substring(awal, m.start)))
        ..add(TextSpan(text: alamat, style: TextStyle(color: warna, decoration: TextDecoration.underline, decorationColor: warna), recognizer: pengenal));
      awal = m.start + alamat.length;
    }
    potongan.add(TextSpan(text: teks.substring(awal)));
    return Text.rich(TextSpan(children: potongan), style: widget.style);
  }
}

/// Gambar penjelas pertanyaan. Hanya dimuat dari tempat sendiri ([KebijakanKonten.gambarTepercaya]).
class GambarPertanyaan extends StatelessWidget {
  const GambarPertanyaan(this.url, {super.key});

  final String url;

  @override
  Widget build(BuildContext context) {
    if (!KebijakanKonten.gambarTepercaya(url)) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: ClipRRect(
          borderRadius: Sudut.rSedang,
          child: GambarJaringan(url, alt: 'Gambar penjelas pertanyaan'),
        ),
      ),
    );
  }
}
