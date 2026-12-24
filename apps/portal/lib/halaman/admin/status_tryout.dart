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

/// Judul peringatan untuk tryout yang sudah terbit.
String judulSudahTerbit(Ujian u, DateTime sekarang) => u.sudahTutup(sekarang) ? 'Tryout ini sudah ditutup' : 'Tryout ini sudah terbit';

/// Akibat menambah atau menghapus soal di tryout yang sudah terbit. Aturannya ada di `functions/src/ujian.ts`: `mulaiSubtes`
/// menetapkan daftar soal peserta, `hitungSkor` menilai atas semua soal subtes, dan nilai yang tersimpan baru berubah saat skor
/// dihitung ulang.
String akibatUbahSoal(Ujian u, DateTime sekarang, {bool tambah = false, bool hapus = false}) {
  final tutup = u.sudahTutup(sekarang);
  return [
    if (tambah)
      tutup
          ? 'Soal tambahan dihitung tidak dijawab bagi semua peserta, sehingga nilainya bisa turun.'
          : 'Soal tambahan tidak muncul bagi peserta yang sudah memulai subtesnya, tetapi tetap dihitung di nilainya.',
    if (hapus) 'Soal yang dihapus tidak ikut dinilai saat skor dihitung.',
    if (hapus && !tutup) 'Peserta yang sedang mengerjakan masih melihatnya sampai halamannya dimuat ulang.',
    if (u.skorDihitung != null) 'Skor sudah dihitung: tekan "Hitung ulang skor" di tab Hasil supaya perubahan ini masuk ke nilai.',
  ].join(' ');
}
