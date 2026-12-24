import 'package:material_ui/material_ui.dart';

import '../../data/model.dart' show Soal;
import '../../tema.dart';
import '../../widget/kotak_nomor.dart';

/// Awalan id soal tryout yang disalin dari bank soal (`b-{id bank}`, kontrak bagian 8.8).
const String awalanSoalBank = 'b-';

/// Kisi nomor soal satu subtes tryout beserta keterangannya. [soal] sudah urut; nomor mengikuti letaknya.
class KisiSoalTryout extends StatelessWidget {
  const KisiSoalTryout({super.key, required this.soal, this.aktifId, required this.padaPilih});

  final List<Soal> soal;
  final String? aktifId;
  final ValueChanged<Soal> padaPilih;

  static bool _tanpaPembahasan(Soal s) => s.pembahasan.trim().isEmpty;
  static bool _dariBank(Soal s) => s.id.startsWith(awalanSoalBank);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      KisiNomor(
        anak: [
          for (final (i, s) in soal.indexed)
            KotakNomor(
              key: ValueKey('nomor-${s.id}'),
              nomor: i + 1,
              keterangan: [_tanpaPembahasan(s) ? 'tanpa pembahasan' : 'ada pembahasan', if (_dariBank(s)) 'dari bank soal'].join(', '),
              nada: _tanpaPembahasan(s) ? Nada.peringatan : null,
              ikon: _tanpaPembahasan(s) ? Icons.warning_amber_rounded : null,
              titik: _dariBank(s),
              aktif: s.id == aktifId,
              onTap: () => padaPilih(s),
            ),
        ],
      ),
      if (soal.any((s) => _tanpaPembahasan(s) || _dariBank(s))) ...[
        const SizedBox(height: Jarak.s2),
        Wrap(
          spacing: Jarak.s4,
          runSpacing: 6,
          children: [
            if (soal.any(_tanpaPembahasan))
              KeteranganNomor(
                teks: 'Tanpa pembahasan',
                tanda: Icon(Icons.warning_amber_rounded, size: 16, color: Nada.peringatan.ikon),
              ),
            if (soal.any(_dariBank)) const KeteranganNomor(teks: 'Dari bank soal', tanda: TitikPakai()),
          ],
        ),
      ],
    ],
  );
}
