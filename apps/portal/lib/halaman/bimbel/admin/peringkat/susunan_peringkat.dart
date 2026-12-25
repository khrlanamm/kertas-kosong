import '../../../../data/bimbel/kontrak.dart' show Kontrak;
import '../../../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/model_program.dart' show TampilNama;
import '../../../../util/bimbel/peringkat.dart';
import '../../../../util/saring.dart' show cocokCari;
import '../../../../util/waktu.dart' show formatAngka;
import '../hadiah/susunan_hadiah.dart' show pesertaDiterima;
import '../pemantauan/hitungan.dart' show barisCsvBerangka;
import '../pendaftar/saring.dart' show IdentitasPeserta;

// Susunan papan peringkat admin dan CSV-nya. Semua fungsi murni; urutan dan peringkat memakai util/bimbel/peringkat.dart.

/// Satu baris papan: peringkat kompetisi standar (seri berbagi nomor) beserta skor lengkapnya.
typedef BarisPapan = ({int peringkat, Skor skor});

/// Urutkan dan beri peringkat seluruh [skor]. Peringkat memakai `poin` mentah (sama dengan peringkat server, A-61);
/// tampilan poin memakai `Skor.poinTampil`.
List<BarisPapan> susunPapan(List<Skor> skor) {
  final peta = {for (final s in skor) s.uid: s};
  final urut = hitungPeringkat([for (final s in skor) (uid: s.uid, nama: s.nama, poin: s.poin, hadir: s.hadir)]);
  return [for (final b in urut) (peringkat: b.peringkat, skor: peta[b.uid]!)];
}

/// Nama seorang peserta untuk admin: nama lengkapnya, atau nama di papan bila [id] null (daftar pendaftar belum termuat, atau orang
/// itu bukan peserta lagi).
String namaPeserta(Skor skor, IdentitasPeserta? id) => labelNama(id?.nama ?? skor.nama);

/// Baris di bawah nama: kelas, nama di papan bila berbeda dari nama lengkapnya, dan email. "Kelas A · di papan: Budi S. · budi@...".
String keteranganPeserta(Skor skor, IdentitasPeserta? id) {
  final kelas = (skor.kelas ?? '').trim();
  return [
    kelas.isEmpty ? labelKelas('') : 'Kelas $kelas',
    if (id != null && namaPeserta(skor, id) != labelNama(skor.nama)) 'di papan: ${labelNama(skor.nama)}',
    if (id != null && id.email.isNotEmpty) id.email,
  ].join(' · ');
}

/// Poin untuk dialog dan pesan admin. Papan peserta menampilkan poin negatif sebagai 0, jadi angka aslinya ikut ditulis: "0 (asli -15)".
String teksPoinAdmin(int poin) => poin < 0 ? '0 (asli ${formatAngka(poin)})' : formatAngka(poin);

/// Saring papan menurut [kueri] pada nama di papan, nama lengkap, dan email. Kueri kosong = semua. Nomor peringkat tidak berubah
/// karena penyaringan.
List<BarisPapan> saringPapan(List<BarisPapan> papan, String kueri, Map<String, IdentitasPeserta> identitas) => [
  for (final b in papan)
    if (cocokCari([labelNama(b.skor.nama), identitas[b.skor.uid]?.nama], kueri, kontak: [identitas[b.skor.uid]?.email])) b,
];

/// Peserta diterima yang belum punya skor, urut nama: belum pernah absen dan belum mendapat poin apa pun. [kelas] null = semua kelas.
/// Kosong bila [skor] sepanjang batas bacanya, karena yang tidak ada di sana belum tentu tanpa skor.
List<PendaftarProgram> pesertaTanpaSkor(Iterable<PendaftarProgram> pendaftar, Iterable<Skor> skor, {String? kelas}) {
  final ada = {for (final s in skor) s.uid};
  if (ada.length >= Kontrak.batasLimitDaftar300) return const [];
  return [
    for (final p in pesertaDiterima(pendaftar))
      if (!ada.contains(p.uid) && (kelas == null || p.kelas == kelas)) p,
  ];
}

/// CSV papan peringkat, lalu [tanpaSkor] tanpa nomor peringkat dan dengan semua angka 0. "Total poin" adalah poin asli (bisa
/// negatif), jadi selalu sama dengan jumlah lima kolom poin sesudahnya. Peserta di luar [identitas] hanya punya nama di papan.
String csvPeringkat(List<BarisPapan> papan, {required Map<String, IdentitasPeserta> identitas, List<PendaftarProgram> tanpaSkor = const []}) {
  const kepala = [
    'Peringkat',
    'Nama lengkap',
    'Email',
    'Nama di papan',
    'Kelas',
    'Total poin',
    'Jumlah hadir',
    'Jumlah lintas kelas',
    'Poin kehadiran',
    'Poin bonus',
    'Poin abstrak',
    'Poin hadiah',
    'Poin koreksi',
  ];
  return barisCsvBerangka([
    kepala,
    for (final (:peringkat, :skor) in papan)
      [
        peringkat,
        identitas[skor.uid]?.nama,
        identitas[skor.uid]?.email,
        labelNama(skor.nama),
        labelKelas(skor.kelas ?? ''),
        skor.poin,
        skor.hadir,
        skor.lintas,
        skor.poinDasarTotal,
        skor.bonus,
        skor.abstrak,
        skor.hadiah,
        skor.koreksi,
      ],
    for (final p in tanpaSkor) [null, p.nama, p.email, null, labelKelas(p.kelas ?? ''), ...List.filled(8, 0)],
  ]);
}

final RegExp _bentukSingkat = RegExp(r'^\S\.$');

/// Nama di `skor` kemungkinan belum sesuai pengaturan `tampilNama` program (nama diganti setelah skor dibuat), jadi perlu
/// hitung ulang. Perkiraan dari bentuk namanya: mode singkat memakai satu kata atau "Kata I."; mode lengkap yang semua
/// nama berkata banyaknya berbentuk "Kata I." dianggap masih singkat.
bool namaPerluHitungUlang(TampilNama mode, List<Skor> skor) {
  final banyakKata = [
    for (final s in skor)
      if (s.nama.trim().contains(RegExp(r'\s'))) s.nama.trim().split(RegExp(r'\s+')),
  ];
  if (banyakKata.isEmpty) return false;
  bool singkat(List<String> kata) => kata.length == 2 && _bentukSingkat.hasMatch(kata.last);
  return switch (mode) {
    TampilNama.singkat => banyakKata.any((k) => !singkat(k)),
    TampilNama.lengkap => banyakKata.every(singkat),
  };
}
