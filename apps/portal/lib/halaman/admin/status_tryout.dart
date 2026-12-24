import '../../data/model.dart' show Ujian;
import '../../tema.dart' show Nada;

/// Status tryout untuk saringan dan label kartu. Diturunkan dari terbit, waktu buka, dan waktu tutup.
enum StatusTryout {
  draf('Draf', 'Draf'),
  belumDibuka('Belum dibuka', 'Terbit · belum dibuka'),
  berlangsung('Berlangsung', 'Sedang berlangsung'),
  ditutup('Ditutup', 'Ditutup');

  const StatusTryout(this.labelChip, this.labelKartu);

  /// Label chip saringan (pendek).
  final String labelChip;

  /// Label status di kartu tryout.
  final String labelKartu;

  Nada? get nada => switch (this) {
    draf => null,
    belumDibuka => Nada.info,
    berlangsung => Nada.sukses,
    ditutup => null,
  };
}

StatusTryout statusTryout(Ujian u, DateTime sekarang) => !u.terbit
    ? StatusTryout.draf
    : u.belumDibuka(sekarang)
    ? StatusTryout.belumDibuka
    : u.sedangBuka(sekarang)
    ? StatusTryout.berlangsung
    : StatusTryout.ditutup;
