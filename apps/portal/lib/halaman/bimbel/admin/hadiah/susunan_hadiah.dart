import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../../../data/bimbel/model_presensi.dart' show Hadiah;
import '../../../../data/model.dart' show Sesi, StatusPendaftar;
import '../../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../../layanan/bimbel/fungsi_bimbel.dart' show ItemHadiah;
import '../../../../util/csv.dart' show barisCsv;
import '../../../../util/peringkat_tryout.dart';

// Susunan editor kampanye poin: penerima, validasi, selisih yang dikirim ke `hadiahAtur`, dan bantuan isi dari peringkat
// tryout. Semua fungsi murni.

/// Satu penerima yang sedang disunting. [poin] null = belum diisi atau bukan bilangan bulat.
typedef BarisPenerima = ({String uid, String nama, String? kelas, int? poin, String catatan});

/// Peserta diterima program (calon penerima), urut nama.
List<PendaftarProgram> pesertaDiterima(Iterable<PendaftarProgram> pendaftar) => [
  for (final p in pendaftar)
    if (p.peran == PeranProgram.peserta && p.status == StatusPendaftar.diterima) p,
]..sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));

/// Baris awal editor dari hadiah tersimpan; nama dan kelas dari [peserta] (uid yang tidak ada lagi tetap tampil dengan
/// nama "Bukan peserta lagi"). Urut nama.
List<BarisPenerima> barisDariHadiah(Iterable<Hadiah> hadiah, Iterable<PendaftarProgram> peserta) {
  final peta = {for (final p in peserta) p.uid: p};
  return [
    for (final h in hadiah)
      (uid: h.uid, nama: peta[h.uid]?.nama ?? 'Bukan peserta lagi', kelas: peta[h.uid]?.kelas, poin: h.poin, catatan: h.catatan),
  ]..sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));
}

/// Baris editor sesudah hadiah tersimpan berganti dari [dasar] menjadi [server], misalnya disimpan admin di perangkat lain. Yang
/// belum diubah admin sejak [dasar] mengikuti server: penerima baru ditambahkan di akhir dengan nama dari [peserta], dan yang
/// sudah ditarik hilang. Yang sudah diubah, ditambahkan, atau dikeluarkan admin di layar ini tetap. Poin dan catatan dinilai
/// sendiri-sendiri, supaya mengetik catatan tidak mengembalikan poin yang baru diganti admin lain.
List<BarisPenerima> ikutiServer({
  required Iterable<Hadiah> dasar,
  required Iterable<Hadiah> server,
  required List<BarisPenerima> baris,
  required Iterable<PendaftarProgram> peserta,
}) {
  final lama = {for (final h in dasar) h.uid: h};
  final kini = {for (final h in server) h.uid: h};
  final hasil = <BarisPenerima>[];
  for (final b in baris) {
    final d = lama[b.uid];
    final h = kini[b.uid];
    final poinDiubah = d == null || b.poin != d.poin;
    final catatanDiubah = d == null || b.catatan.trim() != d.catatan;
    if (h == null) {
      if (poinDiubah || catatanDiubah) hasil.add(b);
      continue;
    }
    hasil.add((
      uid: b.uid,
      nama: b.nama,
      kelas: b.kelas,
      poin: poinDiubah ? b.poin : h.poin,
      // Yang sama di server dibiarkan persis seperti diketik, dengan spasi di ujungnya.
      catatan: catatanDiubah || h.catatan == d.catatan ? b.catatan : h.catatan,
    ));
  }
  final diLayar = {for (final b in baris) b.uid};
  return [...hasil, ...barisDariHadiah(server.where((h) => !diLayar.contains(h.uid) && !lama.containsKey(h.uid)), peserta)];
}

/// Pesan galat poin satu baris, atau null bila sah (1..`Kontrak.batasHadiahPoinMaks`).
String? galatPoin(int? poin) {
  if (poin == null) return 'Isi poin.';
  if (poin < 1) return 'Minimal 1.';
  if (poin > Kontrak.batasHadiahPoinMaks) return 'Maksimal ${Kontrak.batasHadiahPoinMaks}.';
  return null;
}

/// Pesan galat isian poin [teks] seperti yang diketik, atau null bila sah.
String? galatTeksPoin(String teks) {
  final t = teks.trim();
  final poin = int.tryParse(t);
  return poin == null && t.isNotEmpty ? 'Isi bilangan bulat.' : galatPoin(poin);
}

/// Pesan galat catatan satu baris, atau null bila sah.
String? galatCatatan(String catatan) =>
    catatan.trim().length > Kontrak.batasHadiahCatatanMaks ? 'Maksimal ${Kontrak.batasHadiahCatatanMaks} karakter.' : null;

/// Pesan Simpan bila poin penerima bernama [nama] (urut daftar) belum sah.
String pesanPenerimaSalah(List<String> nama) =>
    'Poin ${nama.length} penerima belum benar: ${_sebutNama(nama)}. Isi 1 sampai ${Kontrak.batasHadiahPoinMaks}.';

/// Pesan Simpan bila catatan penerima bernama [nama] melewati batas server. Kolomnya menghitung satu emoji sebagai satu karakter,
/// server dua atau lebih.
String pesanCatatanPanjang(List<String> nama) =>
    'Catatan ${nama.length} penerima terlalu panjang: ${_sebutNama(nama)}. '
    'Pendekkan sampai ${Kontrak.batasHadiahCatatanMaks} karakter; satu emoji dihitung dua atau lebih.';

/// Tiga nama pertama, lalu banyaknya yang lain.
String _sebutNama(List<String> nama) {
  const maks = 3;
  final lain = nama.length - maks;
  return '${nama.take(maks).join(', ')}${lain > 0 ? ', dan $lain lainnya' : ''}';
}

/// Galat judul dan keterangan kampanye (sama dengan batas server), atau daftar kosong.
List<String> galatKepala({required String judul, required String keterangan}) => [
  if (judul.trim().length < Kontrak.batasKampanyeJudulMin) 'Judul kampanye minimal ${Kontrak.batasKampanyeJudulMin} karakter.',
  if (judul.trim().length > Kontrak.batasKampanyeJudulMaks) 'Judul kampanye maksimal ${Kontrak.batasKampanyeJudulMaks} karakter.',
  if (keterangan.trim().length > Kontrak.batasKampanyeKeteranganMaks) 'Keterangan maksimal ${Kontrak.batasKampanyeKeteranganMaks} karakter.',
];

/// Butir `hadiahAtur` yang perlu dikirim supaya hadiah tersimpan sama dengan [baris]: penerima baru, nilai atau catatan
/// yang berubah, dan penerima tersimpan yang dihapus dari daftar (dikirim `poin: 0`). Baris dengan poin tak sah dilewati
/// (validasi menolaknya lebih dulu). Urut seperti [baris], lalu yang dikeluarkan.
List<ItemHadiah> perubahanHadiah(Iterable<Hadiah> tersimpan, Iterable<BarisPenerima> baris) {
  final lama = {for (final h in tersimpan) h.uid: h};
  final uidBaris = <String>{};
  final hasil = <ItemHadiah>[];
  for (final b in baris) {
    uidBaris.add(b.uid);
    final poin = b.poin;
    if (poin == null || galatPoin(poin) != null) continue;
    final catatan = b.catatan.trim();
    final h = lama[b.uid];
    if (h == null || h.poin != poin || h.catatan != catatan) hasil.add(ItemHadiah(uid: b.uid, poin: poin, catatan: catatan));
  }
  for (final h in tersimpan) {
    if (!uidBaris.contains(h.uid)) hasil.add(ItemHadiah(uid: h.uid, poin: 0, catatan: ''));
  }
  return hasil;
}

/// CSV penerima dan poinnya dari hadiah yang [tersimpan] di server. Nama, email, dan kelas dari [peserta]; yang bukan peserta lagi
/// tetap ditulis, tanpa email.
String csvHadiah(Iterable<Hadiah> tersimpan, Iterable<PendaftarProgram> peserta) {
  final email = {for (final p in peserta) p.uid: p.email};
  return barisCsv([
    ['Nama lengkap', 'Email', 'Kelas', 'Poin', 'Catatan'],
    for (final b in barisDariHadiah(tersimpan, peserta)) [b.nama, email[b.uid], b.kelas, b.poin, b.catatan],
  ]);
}

/// Satu baris pilihan pada bantuan tryout: [peringkat] dari hasil tryout (1 = tertinggi, seri berbagi nomor), [peserta] false
/// bila akun itu bukan peserta diterima program (tidak bisa dipilih).
typedef CalonTryout = ({int peringkat, Sesi sesi, bool peserta, String? kelas});

/// Calon penerima dari hasil tryout [sesi]: hanya sesi berskor dan bukan sesi uji, urut peringkat di antara sesi berskor itu.
List<CalonTryout> calonDariTryout(Iterable<Sesi> sesi, Iterable<PendaftarProgram> peserta) {
  final peta = {for (final p in peserta) p.uid: p};
  return [
    for (final (:peringkat, sesi: s) in peringkatSesiTryout(sesi.where((s) => s.skorRata != null && !s.uji)))
      (peringkat: peringkat, sesi: s, peserta: peta.containsKey(s.uid), kelas: peta[s.uid]?.kelas),
  ];
}

/// Uid [jumlah] calon peserta teratas (bukan peserta dilewati), beserta peserta lain yang seri dengan orang terakhirnya.
Set<String> teratas(List<CalonTryout> calon, int jumlah) => {
  for (final c in teratasDenganSeri(calon.where((c) => c.peserta).toList(), jumlah, (c) => c.peringkat)) c.sesi.uid,
};

/// Catatan otomatis untuk penerima dari tryout, dipotong ke batas catatan.
String catatanTryout(int peringkat, String judulTryout) {
  final teks = 'Peringkat $peringkat $judulTryout'.trim();
  return teks.length <= Kontrak.batasHadiahCatatanMaks ? teks : teks.substring(0, Kontrak.batasHadiahCatatanMaks).trimRight();
}

/// Gabungkan [masuk] ke [baris]: uid yang sudah ada diganti poin dan catatannya, yang baru ditambahkan di akhir.
List<BarisPenerima> gabungBaris(List<BarisPenerima> baris, Iterable<BarisPenerima> masuk) {
  final hasil = [...baris];
  for (final m in masuk) {
    final i = hasil.indexWhere((b) => b.uid == m.uid);
    if (i < 0) {
      hasil.add(m);
    } else {
      hasil[i] = (uid: m.uid, nama: hasil[i].nama, kelas: hasil[i].kelas, poin: m.poin, catatan: m.catatan);
    }
  }
  return hasil;
}
