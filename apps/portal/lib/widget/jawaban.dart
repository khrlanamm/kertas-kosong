import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/model.dart';
import '../tema.dart';
import '../util/angka_isian.dart';
import '../util/template.dart';
import 'konten.dart';

/// Ubah soal versi admin menjadi tampilan peserta (untuk pratinjau).
SoalPeserta soalUntukPratinjau(Soal s) => SoalPeserta(
  id: s.id,
  tipe: s.tipe,
  teks: s.teks,
  stimulusId: s.stimulusId,
  opsi: s.opsi,
  pernyataan: s.pernyataan,
  labelBs: s.labelBs,
  isianAngka: s.kunciIsian.numerik,
);

/// Input jawaban untuk semua tipe soal.
///
/// Jika [onUbah] null, tampil hanya-baca. Jika [kunci] diisi, jawaban benar dan salah ditandai
/// (dipakai di pembahasan dan pratinjau admin). Tautan di dalam pilihan hanya aktif di tampilan hanya-baca.
class InputJawaban extends StatelessWidget {
  const InputJawaban({super.key, required this.soal, required this.jawaban, this.onUbah, this.kunci});

  final SoalPeserta soal;
  final Object? jawaban;
  final ValueChanged<Object?>? onUbah;
  final Object? kunci;

  @override
  Widget build(BuildContext context) => switch (soal.tipe) {
    TipeSoal.pg || TipeSoal.pgk => _Pilihan(soal: soal, jawaban: jawaban, onUbah: onUbah, kunci: kunci),
    TipeSoal.bs => _TabelBs(soal: soal, jawaban: jawaban, onUbah: onUbah, kunci: kunci),
    TipeSoal.isian => _Isian(key: ValueKey('isian-${soal.id}'), soal: soal, jawaban: jawaban, onUbah: onUbah, kunci: kunci),
  };
}

class _Pilihan extends StatelessWidget {
  const _Pilihan({required this.soal, required this.jawaban, required this.onUbah, required this.kunci});

  final SoalPeserta soal;
  final Object? jawaban;
  final ValueChanged<Object?>? onUbah;
  final Object? kunci;

  bool get _jamak => soal.tipe == TipeSoal.pgk;

  Set<String> get _dipilih => switch (jawaban) {
    final String s => {s},
    final List l => l.map((e) => '$e').toSet(),
    _ => <String>{},
  };

  Set<String>? get _benar => switch (kunci) {
    final String s => {s},
    final List l => l.map((e) => '$e').toSet(),
    _ => null,
  };

  void _pilih(String id) {
    final ubah = onUbah;
    if (ubah == null) return;
    if (_jamak) {
      final baru = {..._dipilih};
      baru.contains(id) ? baru.remove(id) : baru.add(id);
      ubah(baru.isEmpty ? null : (baru.toList()..sort()));
    } else {
      ubah(_dipilih.contains(id) ? null : id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dipilih = _dipilih;
    final benar = _benar;
    return Column(
      children: [
        for (var i = 0; i < soal.opsi.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _KartuOpsi(
              huruf: hurufOpsi(i),
              teks: soal.opsi[i].teks,
              dipilih: dipilih.contains(soal.opsi[i].id),
              jamak: _jamak,
              status: benar == null
                  ? null
                  : benar.contains(soal.opsi[i].id)
                  ? true
                  : (dipilih.contains(soal.opsi[i].id) ? false : null),
              onTap: onUbah == null ? null : () => _pilih(soal.opsi[i].id),
            ),
          ),
      ],
    );
  }
}

class _KartuOpsi extends StatelessWidget {
  const _KartuOpsi({required this.huruf, required this.teks, required this.dipilih, required this.jamak, this.status, this.onTap});

  final String huruf;
  final String teks;
  final bool dipilih;
  final bool jamak;

  /// true = kunci jawaban, false = dipilih tetapi salah, null = biasa.
  final bool? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final warnaTepi = switch (status) {
      true => Warna.benar,
      false => Warna.salah,
      null => dipilih ? Warna.tinta : Warna.tintaMuda,
    };
    return Semantics(
      button: onTap != null,
      selected: dipilih,
      label: 'Pilihan $huruf${status == null ? '' : status! ? ', jawaban benar' : ', jawabanmu salah'}',
      child: Material(
        color: dipilih ? Warna.tintaMuda.withValues(alpha: 0.6) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: Sudut.rSedang,
          side: BorderSide(color: warnaTepi, width: dipilih || status != null ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: Sudut.rSedang,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: dipilih ? Warna.tinta : Colors.white,
                    shape: jamak ? BoxShape.rectangle : BoxShape.circle,
                    borderRadius: jamak ? Sudut.rKecil : null,
                    border: Border.all(color: dipilih ? Warna.tinta : Warna.garisTegas),
                  ),
                  // Hurufnya sudah disebut di label.
                  child: ExcludeSemantics(
                    child: jamak && dipilih
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        // Dengan teks besar hurufnya mengecil supaya tetap di dalam lingkarannya.
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              huruf,
                              style: TextStyle(fontWeight: FontWeight.w700, color: dipilih ? Colors.white : Warna.tintaTua),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Konten(teks, soal: true, tautanAktif: onTap == null),
                  ),
                ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 4),
                    child: Icon(status! ? Icons.check_circle : Icons.cancel, color: status! ? Warna.benar : Warna.salah),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabelBs extends StatelessWidget {
  const _TabelBs({required this.soal, required this.jawaban, required this.onUbah, required this.kunci});

  final SoalPeserta soal;
  final Object? jawaban;
  final ValueChanged<Object?>? onUbah;
  final Object? kunci;

  Map<String, bool> get _isi => jawaban is Map ? (jawaban as Map).map((k, v) => MapEntry('$k', v == true)) : {};
  Map<String, bool>? get _kunci => kunci is Map ? (kunci as Map).map((k, v) => MapEntry('$k', v == true)) : null;

  /// Lebar kartu paling kecil untuk menaruh kedua kolom jawaban di samping pernyataannya, pada ukuran teks biasa.
  static const double _lebarTabel = 480;

  /// Lebar kata terpanjang di [label] pada ukuran teks sekarang. Tempat yang lebih sempit memenggalnya di tengah ("Memperlema/h").
  static double _lebarKata(BuildContext context, List<String> label, TextStyle? gaya) {
    final pengukur = TextPainter(textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context));
    var lebar = 0.0;
    for (final l in label) {
      pengukur
        ..text = TextSpan(text: l, style: gaya)
        ..layout();
      lebar = math.max(lebar, pengukur.minIntrinsicWidth);
    }
    pengukur.dispose();
    return lebar;
  }

  void _pilih(Map<String, bool> isi, String id, bool nilai) {
    final baru = {...isi};
    if (baru[id] == nilai) {
      baru.remove(id);
    } else {
      baru[id] = nilai;
    }
    onUbah!(baru.isEmpty ? null : baru);
  }

  @override
  Widget build(BuildContext context) {
    final isi = _isi;
    final kunciBs = _kunci;
    final gayaKepala = Theme.of(context).textTheme.labelLarge;
    final skala = MediaQuery.textScalerOf(context).scale(14) / 14;
    final kata = _lebarKata(context, soal.labelBs, gayaKepala);

    Widget pilihan(int i, bool nilai, {required bool bertulisan}) {
      final id = soal.pernyataan[i].id;
      final label = soal.labelBs[nilai ? 0 : 1];
      return _PilihBs(
        label: '$label untuk pernyataan ${i + 1}',
        tulisan: bertulisan ? label : null,
        dipilih: isi[id] == nilai,
        kunci: kunciBs == null ? null : kunciBs[id] == nilai,
        onTap: onUbah == null ? null : () => _pilih(isi, id, nilai),
      );
    }

    return Card(
      child: LayoutBuilder(
        builder: (context, batas) {
          final double kolom = math.max(math.min(skala, 1.5) * 104, kata);
          // Di ponsel dan di pratinjau editor pernyataannya memakai seluruh lebar kartu, dengan kedua jawabannya sebagai tombol di
          // bawahnya: di samping dua kolom jawaban tersisa kurang dari 100 px untuk rumusnya.
          final bertumpuk = batas.maxWidth < math.max(_lebarTabel * skala, kolom * 4);
          final bersebelahan = (batas.maxWidth - 2 * Jarak.s4) / 2 >= _PilihBs.lebarLingkaran + kata;
          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
                decoration: const BoxDecoration(
                  color: Warna.tintaMuda,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(Sudut.besar)),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text('Pernyataan', style: gayaKepala)),
                    if (!bertumpuk)
                      for (final l in soal.labelBs)
                        SizedBox(
                          width: kolom,
                          child: Text(l, textAlign: TextAlign.center, style: gayaKepala),
                        ),
                  ],
                ),
              ),
              for (var i = 0; i < soal.pernyataan.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                if (bertumpuk)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s4, Jarak.s1),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Konten(soal.pernyataan[i].teks, soal: true, tautanAktif: onUbah == null),
                        const SizedBox(height: Jarak.s1),
                        if (bersebelahan)
                          Row(
                            children: [
                              for (final nilai in [true, false]) Expanded(child: pilihan(i, nilai, bertulisan: true)),
                            ],
                          )
                        else
                          for (final nilai in [true, false]) pilihan(i, nilai, bertulisan: true),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s1),
                    child: Row(
                      children: [
                        Expanded(child: Konten(soal.pernyataan[i].teks, soal: true, tautanAktif: onUbah == null)),
                        for (final nilai in [true, false])
                          SizedBox(
                            width: kolom,
                            child: Center(child: pilihan(i, nilai, bertulisan: false)),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PilihBs extends StatelessWidget {
  const _PilihBs({required this.label, required this.tulisan, required this.dipilih, this.kunci, this.onTap});

  /// Namanya untuk pembaca layar, lengkap dengan nomor pernyataannya.
  final String label;

  /// Tulisan di samping lingkarannya. Null di dalam tabel, yang menulisnya sekali di kepala kolom.
  final String? tulisan;
  final bool dipilih;

  /// true jika kolom ini kunci jawabannya (mode pembahasan).
  final bool? kunci;
  final VoidCallback? onTap;

  static const double _diameter = 28;

  /// Lingkarannya beserta jarak ke [tulisan].
  static const double lebarLingkaran = _diameter + Jarak.s2;

  @override
  Widget build(BuildContext context) {
    final tulisan = this.tulisan;
    final keliru = dipilih && kunci == false;
    final tepi = kunci == true ? Warna.benar : (keliru ? Warna.salah : (dipilih ? Warna.tinta : Warna.garisTegas));
    final keterangan = kunci == true ? ', jawaban benar' : (keliru ? ', jawabanmu salah' : '');
    final lingkaran = Container(
      width: _diameter,
      height: _diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dipilih ? (keliru ? Warna.salah : (kunci == true ? Warna.benar : Warna.tinta)) : Colors.white,
        border: Border.all(color: tepi, width: kunci == true ? 3 : 2),
      ),
      // Pembahasan tidak boleh mengandalkan warna: jawaban keliru bertanda silang, kunci yang tidak dipilih bertanda centang.
      child: keliru
          ? const Icon(Icons.close, size: 16, color: Colors.white)
          : dipilih
          ? const Icon(Icons.check, size: 16, color: Colors.white)
          : kunci == true
          ? const Icon(Icons.check, size: 16, color: Warna.benar)
          : null,
    );
    return Semantics(
      button: onTap != null,
      selected: dipilih,
      label: '$label$keterangan',
      // Daerah sentuh paling kecil 48 x 48; lingkarannya sendiri tetap 28.
      child: tulisan == null
          ? InkResponse(
              onTap: onTap,
              radius: 24,
              child: SizedBox.square(dimension: 48, child: Center(child: lingkaran)),
            )
          : InkResponse(
              onTap: onTap,
              containedInkWell: true,
              highlightShape: BoxShape.rectangle,
              borderRadius: Sudut.rKecil,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    lingkaran,
                    const SizedBox(width: Jarak.s2),
                    // Sudah disebut di label.
                    Expanded(child: ExcludeSemantics(child: Text(tulisan, style: Theme.of(context).textTheme.labelLarge))),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Isian extends StatefulWidget {
  const _Isian({super.key, required this.soal, required this.jawaban, required this.onUbah, required this.kunci});

  final SoalPeserta soal;
  final Object? jawaban;
  final ValueChanged<Object?>? onUbah;
  final Object? kunci;

  @override
  State<_Isian> createState() => _IsianState();
}

class _IsianState extends State<_Isian> {
  late final _c = TextEditingController(text: _teks);

  String get _teks => widget.jawaban is String ? widget.jawaban as String : '';

  @override
  void didUpdateWidget(_Isian lama) {
    super.didUpdateWidget(lama);
    // Jawabannya berganti bukan karena diketik di sini, misalnya baru terbaca dari server.
    if (widget.jawaban != lama.jawaban && _teks.trim() != _c.text.trim()) _c.text = _teks;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kunci = widget.kunci is Map ? KunciIsian.dariMap(widget.kunci) : null;
    final angka = widget.soal.isianAngka;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 360,
          child: TextField(
            controller: _c,
            readOnly: widget.onUbah == null,
            maxLength: 100,
            // Bukan papan angka: di iPhone papan angka tidak punya minus dan garis miring, jadi "-3" dan "3/4" tidak bisa diketik.
            keyboardType: TextInputType.text,
            // Istilah dan nama yang sudah benar jangan sampai diganti papan ketik tanpa disadari.
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Jawaban',
              hintText: angka ? 'Contoh: 12, 2,5, 3/4, atau 3 1/2' : 'Ketik jawaban singkat',
              counterText: '',
              helperText: angka && widget.onUbah != null ? keteranganAngka(_c.text) : null,
              // Di layar 320 px dengan teks dua kali, contoh penulisannya baru muncul sesudah baris ketiga.
              helperMaxLines: 6,
              helperStyle: angka && bukanAngka(_c.text) ? const TextStyle(color: Warna.salah) : null,
            ),
            onChanged: (v) {
              if (angka) setState(() {});
              widget.onUbah?.call(v.trim().isEmpty ? null : v);
            },
          ),
        ),
        if (kunci != null) ...[
          const SizedBox(height: 10),
          Text(
            'Jawaban yang diterima: ${kunci.jawaban.join(' / ')}${kunci.numerik && kunci.toleransi > 0 ? ' (toleransi ±${tulisAngkaRingkas(kunci.toleransi)})' : ''}',
            style: const TextStyle(color: Warna.benar, fontWeight: FontWeight.w600),
          ),
        ],
      ],
    );
  }
}
