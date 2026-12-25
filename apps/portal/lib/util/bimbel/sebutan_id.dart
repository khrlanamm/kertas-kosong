// Sebutan slot, pertemuan, dan mapel untuk dibaca panitia. Pesan server memakai id ("A_pu", "A_lbe_1") karena dipakai juga di log;
// layar menggantinya dengan nama mapel, kelas, dan fasenya. Murni: tanpa Flutter dan tanpa jam.

import '../../data/bimbel/model_program.dart';

final RegExp _idSlotPertemuan = RegExp(r'(?:\b[Ss]lot |\bPertemuan )?\b([A-Za-z0-9]+)_([a-z0-9]+)(?:_(\d{1,2}))?\b');
final RegExp _mapelDalamKurung = RegExp(r'\(([a-z0-9]+(?:, [a-z0-9]+)*)\)');
final RegExp _mapelBukanPilihan = RegExp(r'^([a-z0-9]+)(?= bukan pilihan mapel )');

/// [pesan] dengan id diganti sebutannya: slot "A_pu" menjadi "PU kelas A", pertemuan "A_lbe_1" menjadi "LBE kelas A Fase 1". Kata
/// "Slot" atau "Pertemuan" tepat sebelum id ikut dibuang. Id yang mapelnya tidak ada di [program] dibiarkan apa adanya.
String pesanRamah(String pesan, ProgramBimbel program) {
  String? mapel(String id) => program.mapelId(id)?.tampil;
  return pesan
      .replaceAllMapped(_mapelDalamKurung, (m) {
        final nama = [for (final id in m[1]!.split(', ')) mapel(id)];
        return nama.contains(null) ? m[0]! : '(${nama.join(', ')})';
      })
      .replaceFirstMapped(_mapelBukanPilihan, (m) => mapel(m[1]!) ?? m[0]!)
      .replaceAllMapped(_idSlotPertemuan, (m) {
        final nama = mapel(m[2]!);
        if (nama == null) return m[0]!;
        final no = m[3] == null ? null : int.parse(m[3]!);
        final namaFase = no == null ? '' : program.faseNomor(no)?.nama ?? '';
        final fase = no == null ? '' : ' ${namaFase.isEmpty ? 'fase $no' : namaFase}';
        return '$nama kelas ${m[1]}$fase';
      });
}
