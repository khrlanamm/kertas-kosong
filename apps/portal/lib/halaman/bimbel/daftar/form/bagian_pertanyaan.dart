import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../layanan/bimbel/hasil_fungsi.dart' show BerkasKirimKabar;
import '../../../../layanan/bimbel/pilih_foto.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/kabar.dart'
    show
        namaBerkasJawaban,
        namaGambarJawaban,
        pesanBerkasTerlaluBesar,
        pesanBerkasTidakTerbaca,
        pesanBukanPdf,
        sisiMaksGambarJawaban,
        tipeBerkasJawaban,
        ukuranBerkasTeks;
import '../../../../widget/bimbel/berkas_pendaftaran.dart';
import '../../../../widget/bimbel/foto_akun.dart' show pilihGambar;
import '../../../../widget/pertanyaan.dart';
import '../../../kabar/formulir_kabar.dart' show PemilihBerkasJawaban, bacaPilihanBerkas, pilihBerkasJawaban;
import 'isian_form.dart';
import 'kolom.dart';

const String pesanGalatGambarDaftar = 'Gambar harus JPG, PNG, atau WebP dengan ukuran paling besar 2 MB.';
const String pesanGambarMasihDiproses = 'Gambar masih diproses. Tunggu sebentar, lalu kirim lagi.';

/// Pemilih berkas PDF untuk jawaban pendaftaran; diganti di tes.
final pemilihPdfDaftarProvider = Provider<PemilihBerkasJawaban>((ref) => () => pilihBerkasJawaban(ekstensi: const ['pdf']));

/// Pertanyaan program untuk peran ini (teks, pilihan, gambar, PDF). Keadaan jawaban ada di [IsianForm].
class BagianPertanyaan extends ConsumerStatefulWidget {
  const BagianPertanyaan({super.key, required this.isian, required this.programId, required this.nonaktif});

  final IsianForm isian;
  final String programId;
  final bool nonaktif;

  @override
  ConsumerState<BagianPertanyaan> createState() => _BagianPertanyaanState();
}

class _BagianPertanyaanState extends ConsumerState<BagianPertanyaan> {
  IsianForm get _isian => widget.isian;

  Future<void> _pilihPdf(Pertanyaan q) async {
    try {
      final berkas = await bacaPilihanBerkas(ref.read(pemilihPdfDaftarProvider));
      if (berkas == null || !mounted) return;
      final data = berkas.data;
      final terlaluBesar = berkas.ukuran > Kontrak.batasJawabanBerkasMaksByte;
      if (data != null && tipeBerkasJawaban(data) != 'application/pdf') {
        _isian.tolakBerkas(q, pesanBukanPdf, nama: berkas.nama);
      } else if (data == null || terlaluBesar) {
        _isian.tolakBerkas(q, terlaluBesar ? pesanBerkasTerlaluBesar(berkas.ukuran) : pesanBerkasTidakTerbaca, nama: berkas.nama);
      } else {
        _isian.terimaBerkas(q, BerkasKirimKabar(nama: namaBerkasJawaban(berkas.nama), tipe: 'application/pdf', bytes: data));
      }
    } on FormatException catch (e) {
      if (mounted) _isian.tolakBerkas(q, e.message);
    }
  }

  Future<void> _pilihGambarJawaban(Pertanyaan q) async {
    try {
      final perkecil = ref.read(siapkanFotoBersisiProvider);
      final hasil = await pilihGambar(
        ref,
        (bytes) => perkecil(bytes, sisiMaks: sisiMaksGambarJawaban),
        pesanBesar: pesanGalatGambarDaftar,
        maksByte: Kontrak.batasJawabanBerkasMaksByte,
        mulai: () {
          if (mounted) _isian.ubah(() => _isian.gambarDiproses.add(q.id));
        },
      );
      if (!mounted || hasil == null) return;
      _isian.terimaBerkas(q, BerkasKirimKabar(nama: namaGambarJawaban(hasil.nama, hasil.foto.tipe), tipe: hasil.foto.tipe, bytes: hasil.foto.bytes));
    } on FormatException catch (e) {
      if (mounted) _isian.tolakBerkas(q, e.message);
    } finally {
      if (mounted) _isian.ubah(() => _isian.gambarDiproses.remove(q.id));
    }
  }

  Widget _pratinjau(Uint8List bytes, String label) => ClipRRect(
    borderRadius: Sudut.rSedang,
    child: Image.memory(
      bytes,
      height: 160,
      fit: BoxFit.contain,
      semanticLabel: 'Pratinjau gambar untuk $label',
      errorBuilder: (context, error, stack) => const SizedBox(height: 48, child: Icon(Icons.image_not_supported_outlined)),
    ),
  );

  /// Tandai atau batalkan penghapusan berkas tersimpan. Berlaku saat pendaftaran disimpan.
  void _tandaiHapus(Pertanyaan q, bool hapus) => _isian.ubah(() {
    if (hapus) {
      _isian.hapusBerkas.add(q.id);
      _isian.galatPilihBerkas.remove(q.id);
      _isian.catatanBerkas.remove(q.id);
    } else {
      _isian.hapusBerkas.remove(q.id);
    }
  });

  Widget _unggah(Pertanyaan q, bool aktif, String? galat, VoidCallback sesudah) {
    final gambar = q.jenis == JenisPertanyaanDaftar.gambar;
    final baru = _isian.berkasBaru[q.id];
    final tersimpan = _isian.tersimpan(q);
    final dihapus = tersimpan != null && _isian.hapusBerkas.contains(q.id);
    final benda = gambar ? 'Gambar' : 'Berkas';
    final keterangan = baru != null
        ? 'Akan diunggah: ${baru.nama} (${ukuranBerkasTeks(baru.bytes.length)})'
        : dihapus
        ? '$benda ${tersimpan.nama} akan dihapus saat kamu menyimpan.'
        : tersimpan != null
        ? '$benda sudah diunggah: ${tersimpan.nama}. Pilih ${benda.toLowerCase()} lain untuk menggantinya.'
        : gambar
        ? 'JPG, PNG, atau WebP. Gambar diperkecil otomatis sebelum dikirim.'
        : 'PDF, paling besar 2 MB.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IsianUnggah(
          keterangan: keterangan,
          ada: baru != null || _isian.dipertahankan(q) != null,
          aktif: aktif,
          memproses: _isian.gambarDiproses.contains(q.id),
          catatan: _isian.catatanBerkas[q.id],
          galat: galat,
          labelPilih: gambar ? 'Pilih gambar' : 'Pilih berkas',
          labelGanti: gambar ? 'Ganti gambar' : 'Ganti berkas',
          ikon: gambar ? Icons.add_photo_alternate_outlined : Icons.upload_file,
          pratinjau: gambar && baru != null ? _pratinjau(baru.bytes, q.label) : null,
          onPilih: () => unawaited((gambar ? _pilihGambarJawaban(q) : _pilihPdf(q)).then((_) => sesudah())),
          onBatal: baru != null || _isian.galatPilihBerkas[q.id] != null || _isian.catatanBerkas[q.id] != null
              ? () {
                  _isian.batalBerkas(q);
                  sesudah();
                }
              : null,
        ),
        if (baru == null && tersimpan != null)
          Padding(
            padding: const EdgeInsets.only(top: Jarak.s2),
            child: Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!dihapus) TombolBerkasPendaftaran(programId: widget.programId, qid: q.id, judul: q.label),
                if (dihapus)
                  TextButton.icon(
                    key: ValueKey('batal-hapus-${q.id}'),
                    onPressed: aktif
                        ? () {
                            _tandaiHapus(q, false);
                            sesudah();
                          }
                        : null,
                    icon: const Icon(Icons.undo),
                    label: Text('Batalkan', semanticsLabel: 'Batalkan penghapusan ${q.label}'),
                  )
                else if (!q.wajib)
                  TextButton.icon(
                    key: ValueKey('hapus-berkas-${q.id}'),
                    onPressed: aktif
                        ? () {
                            _tandaiHapus(q, true);
                            sesudah();
                          }
                        : null,
                    icon: const Icon(Icons.delete_outline),
                    label: Text('Hapus berkas', semanticsLabel: 'Hapus berkas ${q.label}'),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _pertanyaan(Pertanyaan q) {
    final aktif = !widget.nonaktif;
    // FormField menyambungkan galat tiap pertanyaan ke Form: tampil sejak kirim ditolak, lalu mengikuti isian terkini.
    return FormField<int>(
      key: ValueKey('pertanyaan-${q.id}'),
      initialValue: 0,
      validator: (_) => _isian.cekJawaban(q),
      builder: (f) {
        void sesudah() {
          if (f.mounted) f.didChange((f.value ?? 0) + 1);
        }

        // Pilihan berkas yang ditolak langsung terlihat, tanpa menunggu tombol kirim. Kalimat validator (yang dibacakan Form) menyebut
        // nama pertanyaannya; di bawah isian cukup yang singkat.
        final galat = _isian.galatPilihBerkas[q.id] ?? (f.hasError ? _isian.cekJawabanSingkat(q) : null);
        final Widget isi = switch (q.jenis) {
          JenisPertanyaanDaftar.teks => IsianTeks(
            controller: _isian.jawaban(q.id),
            maks: q.maksTeks,
            lipat: 200,
            aktif: aktif,
            galat: galat,
            onChanged: (_) => sesudah(),
          ),
          JenisPertanyaanDaftar.pilihan => IsianSatuPilihan(
            opsi: q.opsi,
            dipilih: _isian.opsiTerpilih(q),
            wajib: q.wajib,
            aktif: aktif,
            galat: galat,
            ambangDaftar: ambangDaftarPilihan,
            onPilih: (v) {
              _isian.ubah(() => v == null ? _isian.pilihan.remove(q.id) : _isian.pilihan[q.id] = v);
              sesudah();
            },
          ),
          JenisPertanyaanDaftar.gambar || JenisPertanyaanDaftar.berkas => _unggah(q, aktif, galat, sesudah),
        };
        return BlokPertanyaan(
          label: q.label,
          wajib: q.wajib,
          salah: galat != null,
          keterangan: q.keterangan.isEmpty && q.ilustrasi == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (q.keterangan.isNotEmpty) TeksBertautan(q.keterangan, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
                    if (q.ilustrasi != null) ...[const SizedBox(height: Jarak.s2), GambarPertanyaan(q.ilustrasi!)],
                  ],
                ),
          child: isi,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      JudulBagian(BagianForm.pertanyaan.judul, keterangan: 'Yang bertanda * wajib diisi.'),
      for (final (i, q) in _isian.pertanyaan.indexed) ...[
        if (i > 0) const SizedBox(height: Jarak.s6),
        SizedBox(key: _isian.jangkar('tanya/${q.id}'), height: 0),
        _pertanyaan(q),
      ],
      if (_isian.cekTotalBerkas() case final g?) ...[
        const SizedBox(height: Jarak.s3),
        SizedBox(key: _isian.jangkar('berkas-total'), height: 0),
        Text(g, style: gayaGalat(context)),
      ],
    ],
  );
}
