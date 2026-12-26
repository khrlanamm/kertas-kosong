import '../../data/model.dart' show MetodeSkor, Ujian;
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

/// Akibat menambah, mengubah, atau menghapus soal di tryout yang sudah terbit. Aturannya ada di `functions/src`: `mulaiSubtes` (ujian.ts)
/// menetapkan daftar soal peserta, dan nilai yang tersimpan baru berubah saat `hitungSkor` (skorTryout.ts) dijalankan lagi.
/// Metode bobot menilai atas semua soal subtes; metode IRT hanya atas soal yang disajikan ke peserta itu.
String akibatUbahSoal(Ujian u, DateTime sekarang, {bool tambah = false, bool ubah = false, bool hapus = false}) {
  final tutup = u.sudahTutup(sekarang);
  final irt = u.pengaturan.metodeSkor == MetodeSkor.irt;
  return [
    if (tambah)
      switch ((irt, tutup)) {
        (false, true) => 'Soal tambahan dihitung tidak dijawab bagi semua peserta, sehingga nilainya bisa turun.',
        (false, false) => 'Soal tambahan tidak muncul bagi peserta yang sudah memulai subtesnya, tetapi tetap dihitung di nilainya.',
        (true, true) => 'Soal tambahan tidak memengaruhi skor, karena tidak pernah tampil ke peserta.',
        (true, false) => 'Soal tambahan tidak muncul bagi peserta yang sudah memulai subtesnya, dan tidak dihitung di skor mereka.',
      },
    if (ubah && !tutup) 'Peserta yang sedang mengerjakan melihat versi lama sampai halamannya dimuat ulang.',
    if (ubah) 'Kunci baru dipakai untuk semua jawaban, termasuk yang sudah dikumpulkan, saat skor dihitung.',
    if (hapus) 'Soal yang dihapus tidak ikut dinilai saat skor dihitung.',
    if (hapus && !tutup) 'Peserta yang sedang mengerjakan masih melihatnya sampai halamannya dimuat ulang.',
    if (u.skorDihitung != null)
      irt
          ? 'Skor sudah terbit: tekan "Hitung ulang skor" di tab Hasil, lalu terbitkan lagi supaya perubahan ini masuk ke skor peserta.'
          : 'Skor sudah dihitung: tekan "Hitung ulang skor" di tab Hasil supaya perubahan ini masuk ke nilai.',
  ].join(' ');
}

/// Akibat menambah atau memindah subtes, atau mengubah durasinya, di tryout yang sudah terbit; null bila tidak ada yang perlu
/// ditanyakan. Subtes yang tidak dikerjakan bernilai 200, dan pada metode IRT subtes dengan kurang dari 50 peserta meniadakan skor
/// rata-rata semua orang (`olahSkor.ts`).
String? akibatUbahSubtes(Ujian u, DateTime sekarang, {bool tambah = false, bool pindah = false, bool durasi = false}) {
  if (!u.terbit || u.belumDibuka(sekarang)) return null;
  if (u.sudahTutup(sekarang)) {
    if (!tambah) return null;
    final akibat = u.pengaturan.metodeSkor == MetodeSkor.irt
        ? 'Skor rata-rata tidak tersedia untuk semua peserta bila skor dihitung lagi.'
        : 'Subtes itu dihitung 200 untuk semua peserta saat skor dihitung lagi.';
    return 'Tryout sudah ditutup, jadi tidak ada yang bisa mengerjakan subtes baru. $akibat';
  }
  if (tambah) {
    return [
      'Peserta yang sudah selesai harus membuka tryout ini lagi untuk mengerjakan subtes baru. Yang tidak mengerjakannya dihitung '
          '200 untuk subtes itu, sehingga skor rata-ratanya turun.',
      if (u.pengaturan.metodeSkor == MetodeSkor.irt)
        'Bila yang mengerjakannya kurang dari 50 orang, skor rata-rata tidak tersedia untuk semua peserta.',
    ].join(' ');
  }
  if (pindah && !u.pengaturan.urutanBebas) {
    return 'Urutan baru langsung berlaku. Peserta yang belum selesai mengikuti urutan ini mulai subtes berikutnya.';
  }
  return durasi ? 'Durasi baru hanya berlaku bagi peserta yang belum memulai subtes ini.' : null;
}

/// Langkah berikutnya bila peserta tryout belum punya skor rata-rata (bantuan "dari tryout" di hadiah dan kabar).
String pesanBelumAdaSkor(Ujian u) {
  if (u.skorDihitung != null && u.skorMetode == MetodeSkor.irt) {
    return 'Skor sudah terbit, tetapi tanpa skor rata-rata karena ada subtes yang pesertanya terlalu sedikit.';
  }
  return u.pengaturan.metodeSkor == MetodeSkor.irt
      ? 'Di halaman Hasil tryout, hitung skor dan periksa pratinjaunya, lalu tekan Terbitkan skor.'
      : 'Hitung skor dulu di halaman Hasil tryout.';
}
