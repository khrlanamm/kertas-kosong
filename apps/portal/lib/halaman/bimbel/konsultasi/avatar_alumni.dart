import 'package:material_ui/material_ui.dart';

import '../../../tema.dart';
import '../../../widget/konten.dart' show KebijakanKonten;

final RegExp _spasi = RegExp(r'\s+');

/// Inisial avatar: huruf pertama dua kata pertama nama ("Siti Aminah" menjadi "SA"), atau "?" bila nama kosong.
String inisialAlumni(String nama) {
  final kata = nama.trim().split(_spasi).where((k) => k.isNotEmpty).take(2);
  if (kata.isEmpty) return '?';
  return [for (final k in kata) String.fromCharCode(k.runes.first).toUpperCase()].join();
}

/// Foto bulat satu orang di direktori Konsultasi Jurusan. Foto hanya dimuat dari Storage proyek sendiri
/// ([KebijakanKonten.gambarTepercaya]); tanpa foto, URL asing, atau foto gagal dimuat, tampil inisial nama. Hiasan saja:
/// nama orangnya selalu tertulis di sebelahnya, jadi avatar disembunyikan dari pembaca layar.
class AvatarAlumni extends StatelessWidget {
  const AvatarAlumni({super.key, required this.nama, this.fotoUrl, this.ukuran = 48});

  final String nama;
  final String? fotoUrl;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final inisial = SizedBox.square(
      dimension: ukuran,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: Warna.tintaMuda, shape: BoxShape.circle),
        child: Padding(
          padding: EdgeInsets.all(ukuran * 0.22),
          // Inisial ikut mengecil di dalam lingkaran supaya tidak meluap pada skala teks besar.
          child: FittedBox(
            child: Text(
              inisialAlumni(nama),
              style: TextStyle(color: Warna.tintaTua, fontWeight: FontWeight.w700, fontSize: ukuran * 0.4),
            ),
          ),
        ),
      ),
    );
    final url = fotoUrl;
    final Widget isi = url == null || url.isEmpty || !KebijakanKonten.gambarTepercaya(url)
        ? inisial
        : ClipOval(
            child: Image.network(
              url,
              width: ukuran,
              height: ukuran,
              fit: BoxFit.cover,
              // Foto dari Firebase Storage dimuat lewat elemen <img> bila CORS bucket belum diatur.
              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
              errorBuilder: (context, error, stack) => inisial,
            ),
          );
    return ExcludeSemantics(child: isi);
  }
}
