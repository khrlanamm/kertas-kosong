import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'umum.dart' show NamaDialog;

/// Nama lain yang lazim diketik, huruf kecil, berkunci nama baku di `assets/negara.json`.
const Map<String, List<String>> namaLainNegara = {
  'Amerika Serikat': ['usa', 'amrik', 'united states'],
  'Arab Saudi': ['saudi arabia'],
  'Belanda': ['netherlands', 'holland'],
  'Brasil': ['brazil'],
  'Ceko': ['czech'],
  'Filipina': ['philippines'],
  'Hong Kong DAK Tiongkok': ['hongkong'],
  'Hungaria': ['hongaria', 'hungary'],
  'Inggris Raya': ['uk', 'england', 'britania', 'united kingdom'],
  'Irlandia': ['ireland'],
  'Italia': ['italy'],
  'Jepang': ['japan'],
  'Jerman': ['germany'],
  'Kamboja': ['cambodia'],
  'Kanada': ['canada'],
  'Korea Selatan': ['korsel', 'south korea'],
  'Makau DAK Tiongkok': ['macau', 'macao'],
  'Maroko': ['morocco'],
  'Meksiko': ['mexico'],
  'Mesir': ['egypt'],
  'Norwegia': ['norway'],
  'Prancis': ['perancis', 'france'],
  'Rusia': ['russia'],
  'Selandia Baru': ['new zealand'],
  'Singapura': ['singapore'],
  'Spanyol': ['spain'],
  'Swedia': ['sweden'],
  'Swiss': ['switzerland'],
  'Tiongkok': ['cina', 'china'],
  'Turki': ['turkey', 'turkiye', 'türkiye'],
  'Uni Emirat Arab': ['uea', 'uae', 'dubai', 'abu dhabi'],
  'Yaman': ['yemen'],
  'Yordania': ['jordan'],
};

final RegExp _spasi = RegExp(r'\s+');

/// [negara] tampil untuk ketikan [q]: namanya memuat ketikan itu, atau salah satu [namaLainNegara] diawali ketikan itu. Huruf
/// besar, spasi, bentuk tanda petik, dan aksen diabaikan: "hongkong" menemukan Hong Kong, dan "cote d'ivoire" menemukan
/// "Côte d’Ivoire" (satu-satunya nama beraksen di daftar).
bool cocokNegara(String negara, String q) {
  String rapat(String s) => s.toLowerCase().replaceAll(_spasi, '').replaceAll('’', "'").replaceAll('ô', 'o');
  final cari = rapat(q);
  return rapat(negara).contains(cari) || (namaLainNegara[negara] ?? const []).any((n) => rapat(n).startsWith(cari));
}

/// Kolom "Negara": tampak seperti kolom isian dan membuka dialog berisi kotak cari dan daftar. Dialog dipakai supaya hampir
/// dua ratus negara bisa dicari, juga saat keyboard ponsel terbuka.
class KolomNegara extends StatefulWidget {
  const KolomNegara({super.key, required this.nilai, required this.daftar, required this.onChanged, required this.pesanKosong});

  /// Negara tersimpan; yang tidak ada di [daftar] dianggap belum dipilih.
  final String? nilai;
  final List<String> daftar;
  final ValueChanged<String> onChanged;
  final String pesanKosong;

  @override
  State<KolomNegara> createState() => _KolomNegaraState();
}

class _KolomNegaraState extends State<KolomNegara> {
  final _fokus = FocusNode(debugLabel: 'kolom-negara');
  bool _terfokus = false;
  bool _disorot = false;

  @override
  void dispose() {
    _fokus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s3),
    child: FormField<String>(
      initialValue: widget.daftar.contains(widget.nilai) ? widget.nilai : null,
      validator: (v) => v == null ? widget.pesanKosong : null,
      builder: (f) {
        Future<void> buka() async {
          // Fokus dipindah ke kolom ini dulu: keyboard kolom lama tertutup, dan setelah dialog ditutup fokus kembali ke sini.
          _fokus.requestFocus();
          final pilihan = await showDialog<String>(context: context, builder: (_) => _DialogNegara(daftar: widget.daftar, terpilih: f.value));
          if (!f.mounted) return;
          _fokus.requestFocus();
          if (pilihan == null) return;
          widget.onChanged(pilihan);
          f.didChange(pilihan);
        }

        return Semantics(
          container: true,
          button: true,
          child: InkWell(
            focusNode: _fokus,
            onFocusChange: (v) => setState(() => _terfokus = v),
            onHover: (v) => setState(() => _disorot = v),
            onTap: buka,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: InputDecorator(
                // Latar isian yang pekat menutupi sorotan InkWell, jadi fokus dan sorotan digambar oleh dekorasinya.
                isFocused: _terfokus,
                isHovering: _disorot,
                decoration: InputDecoration(labelText: 'Negara', errorText: f.errorText, errorMaxLines: 3, suffixIcon: const Icon(Icons.search)),
                // Ukuran huruf disamakan dengan kolom pilihan di sekitarnya.
                child: Text(f.value ?? 'Pilih negara', style: Theme.of(context).textTheme.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _DialogNegara extends StatefulWidget {
  const _DialogNegara({required this.daftar, required this.terpilih});

  final List<String> daftar;
  final String? terpilih;

  @override
  State<_DialogNegara> createState() => _DialogNegaraState();
}

class _DialogNegaraState extends State<_DialogNegara> {
  final _cari = TextEditingController();
  final _gulir = ScrollController();

  @override
  void dispose() {
    _cari.dispose();
    _gulir.dispose();
    super.dispose();
  }

  void _saring(String _) {
    // Hasil baru selalu dibaca dari atas.
    if (_gulir.hasClients) _gulir.jumpTo(0);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final ukuran = MediaQuery.sizeOf(context);
    final sempit = ukuran.width < 600 || ukuran.height < 500;
    final tampil = [for (final n in widget.daftar) if (cocokNegara(n, _cari.text)) n];
    // Hanya satu baris di atas daftar, supaya daftarnya tetap terlihat saat keyboard memakan setengah layar.
    final isi = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s2, Jarak.s2),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('cari-negara'),
                  controller: _cari,
                  // Di ponsel keyboard baru muncul saat kotak cari diketuk, supaya daftarnya terlihat dulu.
                  autofocus: !sempit,
                  textInputAction: TextInputAction.search,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Cari negara', prefixIcon: Icon(Icons.search)),
                  onChanged: _saring,
                ),
              ),
              IconButton(tooltip: 'Tutup daftar negara', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Expanded(
          child: tampil.isEmpty
              ? const SingleChildScrollView(padding: EdgeInsets.all(Jarak.s5), child: Text('Tidak ada negara yang cocok dengan pencarian.'))
              : ListView.builder(
                  controller: _gulir,
                  itemCount: tampil.length,
                  itemBuilder: (context, i) {
                    final nama = tampil[i];
                    final dipilih = nama == widget.terpilih;
                    return ListTile(
                      title: Text(nama),
                      selected: dipilih,
                      trailing: dipilih ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.of(context).pop(nama),
                    );
                  },
                ),
        ),
      ],
    );
    const judul = 'Pilih negara';
    if (sempit) return Dialog.fullscreen(child: NamaDialog(judul: judul, child: SafeArea(child: isi)));
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: NamaDialog(judul: judul, child: SizedBox(width: 420, height: 560, child: isi)),
    );
  }
}
