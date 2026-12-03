import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../tema.dart';

/// Kode QR (tanpa gambar jaringan): matriks modul dihitung lokal dan digambar dengan satu [Path].
///
/// Zona tenang 4 modul dan latar putih selalu disertakan supaya terbaca kamera.
/// Ukuran modul dibulatkan ke piksel bulat sehingga tidak ada celah antarmodul;
/// bila [ukuran] tidak habis dibagi, kode dipusatkan dengan sisa ruang kosong.
class KodeQr extends StatefulWidget {
  const KodeQr({super.key, required this.data, required this.ukuran, this.labelSemantik = 'Kode QR absen'});

  /// Isi kode (misalnya URL absen). Kosong atau terlalu panjang menampilkan kotak pesan.
  final String data;

  /// Sisi kotak (piksel logis), termasuk zona tenang.
  final double ukuran;

  /// Label pembaca layar untuk gambar kode.
  final String labelSemantik;

  /// Panjang data maksimum (karakter). URL absen jauh di bawah ini; batas ini menjaga biaya hitung.
  static const batasKarakter = 1000;

  /// Lebar zona tenang dalam modul (standar QR: 4).
  static const zonaTenang = 4;

  /// Matriks modul (`true` = gelap) untuk [data], atau `null` bila kosong, terlalu panjang, atau gagal dibuat.
  /// Deterministik: data yang sama selalu menghasilkan matriks yang sama.
  static List<List<bool>>? matriks(String data) {
    if (data.isEmpty || data.length > batasKarakter) return null;
    try {
      final kode = QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M);
      final gambar = QrImage(kode);
      final n = gambar.moduleCount;
      return List.generate(n, (baris) => List.generate(n, (kolom) => gambar.isDark(baris, kolom), growable: false), growable: false);
    } on InputTooLongException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  State<KodeQr> createState() => _KodeQrState();
}

class _KodeQrState extends State<KodeQr> {
  late List<List<bool>>? _matriks = KodeQr.matriks(widget.data);

  @override
  void didUpdateWidget(KodeQr lama) {
    super.didUpdateWidget(lama);
    if (lama.data != widget.data) _matriks = KodeQr.matriks(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    final matriks = _matriks;
    if (matriks == null) {
      final pesan = widget.data.isEmpty ? 'Kode QR belum tersedia.' : 'Data kode QR terlalu panjang.';
      return SizedBox.square(
        dimension: widget.ukuran,
        child: DecoratedBox(
          decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garis)),
          child: Padding(
            padding: const EdgeInsets.all(Jarak.s3),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(pesan, textAlign: TextAlign.center, style: const TextStyle(color: Warna.tinta700, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      label: widget.labelSemantik,
      image: true,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: widget.ukuran,
          child: CustomPaint(painter: _PelukisQr(matriks)),
        ),
      ),
    );
  }
}

class _PelukisQr extends CustomPainter {
  _PelukisQr(this.matriks);

  final List<List<bool>> matriks;

  @override
  void paint(Canvas canvas, Size size) {
    final sisi = size.shortestSide;
    final total = matriks.length + 2 * KodeQr.zonaTenang;
    // Modul bulat (minimal 1 piksel) supaya tepi modul jatuh di piksel bulat dan tanpa celah.
    final modul = (sisi / total).floorToDouble().clamp(1.0, double.infinity);
    final lebarKode = modul * total;
    final asal = Offset(((size.width - lebarKode) / 2).floorToDouble(), ((size.height - lebarKode) / 2).floorToDouble());

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Rect.fromLTWH(asal.dx, asal.dy, lebarKode, lebarKode), Paint()..color = Colors.white..isAntiAlias = false);

    final jalur = Path();
    for (var baris = 0; baris < matriks.length; baris++) {
      final data = matriks[baris];
      for (var kolom = 0; kolom < data.length; kolom++) {
        if (!data[kolom]) continue;
        jalur.addRect(Rect.fromLTWH(asal.dx + (kolom + KodeQr.zonaTenang) * modul, asal.dy + (baris + KodeQr.zonaTenang) * modul, modul, modul));
      }
    }
    canvas.drawPath(jalur, Paint()..color = Warna.tinta900..isAntiAlias = false);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisQr lama) => !identical(lama.matriks, matriks);
}
