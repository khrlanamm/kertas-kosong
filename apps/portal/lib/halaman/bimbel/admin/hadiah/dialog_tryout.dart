import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../../../data/bimbel/model_presensi.dart' show SumberKampanye;
import '../../../../data/model.dart' show Ujian;
import '../../../../data/providers.dart' show semuaUjianProvider, sesiUjianProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/waktu.dart' show formatSkor;
import '../../../../widget/umum.dart';
import '../../../admin/status_tryout.dart' show pesanBelumAdaSkor;
import 'susunan_hadiah.dart';

/// Hasil bantuan "Ambil dari tryout": tryout asal dan penerima terpilih (poin sama untuk semua, catatan peringkatnya).
typedef HasilDialogTryout = ({SumberKampanye sumber, List<BarisPenerima> baris});

/// Dialog memilih penerima kampanye dari peringkat tryout milik program [programId]. [peserta] = peserta diterima program;
/// akun lain di hasil tryout ditandai dan tidak bisa dipilih. Null bila dibatalkan.
Future<HasilDialogTryout?> tampilkanDialogTryout(BuildContext context, {required String programId, required List<PendaftarProgram> peserta}) =>
    showDialog<HasilDialogTryout>(context: context, builder: (_) => _DialogTryout(programId: programId, peserta: peserta));

/// Paling banyak sekian baris hasil tryout yang ditampilkan untuk dipilih.
const int _barisMaks = 50;

class _DialogTryout extends ConsumerStatefulWidget {
  const _DialogTryout({required this.programId, required this.peserta});

  final String programId;
  final List<PendaftarProgram> peserta;

  @override
  ConsumerState<_DialogTryout> createState() => _DialogTryoutState();
}

class _DialogTryoutState extends ConsumerState<_DialogTryout> {
  final TextEditingController _jumlah = TextEditingController(text: '3');
  final TextEditingController _poin = TextEditingController(text: '10');
  String? _ujianId;
  Set<String> _dipilih = {};

  /// Yang tercentang otomatis lebih banyak daripada yang diminta, karena ada yang skornya sama di batasnya.
  bool _seri = false;

  /// Tryout yang pilihannya sudah diisi otomatis (N teratas), supaya tidak diisi ulang tiap kali dibangun.
  String? _terisiUntuk;
  bool _dicoba = false;

  @override
  void dispose() {
    _jumlah.dispose();
    _poin.dispose();
    super.dispose();
  }

  int? get _nilaiPoin => int.tryParse(_poin.text.trim());

  void _centang(List<CalonTryout> calon, int jumlah) {
    _dipilih = teratas(calon, jumlah);
    _seri = _dipilih.length > jumlah;
  }

  void _centangTeratas(List<CalonTryout> calon) {
    final n = int.tryParse(_jumlah.text.trim()) ?? 0;
    setState(() => _centang(calon, n.clamp(0, _barisMaks)));
  }

  void _pakai(Ujian ujian, List<CalonTryout> calon) {
    setState(() => _dicoba = true);
    if (galatPoin(_nilaiPoin) != null || _dipilih.isEmpty) return;
    final poin = _nilaiPoin!;
    Navigator.pop<HasilDialogTryout>(context, (
      sumber: (ujianId: ujian.id, judulUjian: ujian.judul),
      baris: [
        for (final c in calon)
          if (_dipilih.contains(c.sesi.uid)) (uid: c.sesi.uid, nama: c.sesi.nama, kelas: c.kelas, poin: poin, catatan: catatanTryout(c.peringkat, ujian.judul)),
      ],
    ));
  }

  Widget _pilihUjian(List<Ujian> milik) {
    if (milik.isEmpty) {
      return const Kosong(
        ikon: Icons.quiz_outlined,
        judul: 'Belum ada tryout untuk program ini',
        pesan: 'Hubungkan tryout ke program ini di halaman Tryout, lalu coba lagi.',
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: _ujianId,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Tryout'),
      items: [for (final u in milik) DropdownMenuItem(value: u.id, child: Text(u.judul, overflow: TextOverflow.ellipsis))],
      onChanged: (v) => setState(() {
        _ujianId = v;
        _dipilih = {};
        _terisiUntuk = null;
      }),
    );
  }

  Widget _daftarCalon(Ujian ujian) {
    final sesi = ref.watch(sesiUjianProvider(ujian.id));
    return sesi.when(
      loading: () => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Memuat(pesan: 'Memuat hasil tryout...')),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(sesiUjianProvider(ujian.id))),
      data: (daftar) {
        final calon = calonDariTryout(daftar, widget.peserta);
        if (calon.isEmpty) {
          return Kosong(ikon: Icons.calculate_outlined, judul: 'Belum ada skor', pesan: pesanBelumAdaSkor(ujian));
        }
        if (_terisiUntuk != ujian.id) {
          _terisiUntuk = ujian.id;
          _centang(calon, int.tryParse(_jumlah.text.trim()) ?? 3);
        }
        final tampil = calon.take(_barisMaks).toList();
        final tema = Theme.of(context).textTheme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 140,
                  child: TextField(
                    controller: _jumlah,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Jumlah teratas'),
                  ),
                ),
                OutlinedButton(onPressed: () => _centangTeratas(calon), child: const Text('Centang teratas')),
              ],
            ),
            const SizedBox(height: Jarak.s2),
            Text(
              '${_dipilih.length} dipilih. ${_seri ? 'Termasuk peserta lain yang skornya sama. ' : ''}Peringkat menurut skor tryout; akun yang '
              'bukan peserta program tidak bisa dipilih.',
              style: tema.bodySmall,
            ),
            const SizedBox(height: Jarak.s2),
            for (final c in tampil)
              CheckboxListTile(
                key: ValueKey('calon-${c.sesi.uid}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _dipilih.contains(c.sesi.uid),
                onChanged: c.peserta
                    ? (v) => setState(() {
                        _seri = false;
                        _dipilih = {..._dipilih};
                        if (v ?? false) {
                          _dipilih.add(c.sesi.uid);
                        } else {
                          _dipilih.remove(c.sesi.uid);
                        }
                      })
                    : null,
                title: Text('${c.peringkat}. ${c.sesi.nama.isEmpty ? 'Tanpa nama' : c.sesi.nama}'),
                subtitle: Text(
                  c.peserta
                      ? 'Skor ${formatSkor(c.sesi.skorRata!, desimal: 2)}${c.kelas == null ? '' : ' · Kelas ${c.kelas}'}'
                      : 'Skor ${formatSkor(c.sesi.skorRata!, desimal: 2)} · Bukan peserta program',
                ),
              ),
            if (calon.length > tampil.length) Text('Hanya $_barisMaks teratas yang ditampilkan.', style: tema.bodySmall),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ujian = ref.watch(semuaUjianProvider);
    final milik = [
      for (final u in ujian.value ?? const <Ujian>[])
        if (u.programId == widget.programId) u,
    ];
    final terpilih = milik.where((u) => u.id == _ujianId).firstOrNull;
    final galatNilai = _dicoba ? galatPoin(_nilaiPoin) : null;
    return AlertDialog(
      title: const Text('Ambil dari tryout'),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ujian.isLoading && !ujian.hasValue)
              const Memuat(pesan: 'Memuat tryout...')
            else if (ujian.hasError && !ujian.hasValue)
              PesanGalat(GalatBimbel.dari(ujian.error!).pesan, ulangi: () => ref.invalidate(semuaUjianProvider))
            else
              _pilihUjian(milik),
            if (terpilih != null) ...[
              const SizedBox(height: Jarak.s3),
              TextField(
                controller: _poin,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Poin untuk tiap yang dipilih',
                  helperText: '1 sampai ${Kontrak.batasHadiahPoinMaks}. Bisa diubah per orang setelah ini.',
                  errorText: galatNilai,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: Jarak.s3),
              _daftarCalon(terpilih),
              if (_dicoba && _dipilih.isEmpty) ...[
                const SizedBox(height: Jarak.s2),
                const Text('Pilih minimal satu peserta.', style: TextStyle(color: Warna.salah)),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: terpilih == null ? null : () => _pakai(terpilih, calonDariTryout(ref.read(sesiUjianProvider(terpilih.id)).value ?? const [], widget.peserta)),
          child: const Text('Pakai'),
        ),
      ],
    );
  }
}
