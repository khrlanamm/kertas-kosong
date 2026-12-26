import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/model.dart';

import '../bantu/fixture_bimbel.dart';

// Kabar contoh untuk tes layar kabar: info umum atau program, dan formulir SNBP ringkas dengan pertanyaan bersyarat, berkas,
// dan pilihan ganda. Waktu tetap [sekarangKabar].

final DateTime sekarangKabar = DateTime.utc(2027, 3, 26, 3);

const Pengguna penggunaKabar = Pengguna(uid: uidPesertaContoh, nama: 'Siti Aminah', email: 'p@contoh.id', peran: Peran.siswa);

/// Pendaftaran diterima peserta kelas A di program contoh (sumber keanggotaan kabar).
Pendaftar pendaftarKabar() => Pendaftar(
  uid: uidPesertaContoh,
  programId: idProgramContoh,
  email: 'p@contoh.id',
  status: StatusPendaftar.diterima,
  kelas: 'A',
  peran: 'peserta',
  data: penggunaKabar,
  dibuat: DateTime.utc(2027, 1, 1),
);

const FormulirKabar formulirKabarContoh = FormulirKabar(
  pertanyaan: [
    PertanyaanKabar(id: 'status', label: 'Status SNBP', jenis: JenisPertanyaan.pilihan, wajib: true, opsi: [OpsiKabar(id: 'ya', label: 'Ya'), OpsiKabar(id: 'tidak', label: 'Tidak')]),
    PertanyaanKabar(id: 'kampus', label: 'Kampus', jenis: JenisPertanyaan.teks, wajib: true, maks: 50, tampilJika: (id: 'status', nilai: 'ya')),
    PertanyaanKabar(id: 'bukti', label: 'Bukti', jenis: JenisPertanyaan.berkas, tampilJika: (id: 'status', nilai: 'ya')),
    PertanyaanKabar(id: 'saran', label: 'Saran', jenis: JenisPertanyaan.teks, maks: 300),
    PertanyaanKabar(id: 'minat', label: 'Minat', jenis: JenisPertanyaan.pilihan, banyak: true, opsi: [OpsiKabar(id: 'to', label: 'Tryout'), OpsiKabar(id: 'kj', label: 'Konsultasi')]),
  ],
);

/// Kabar info terbit. [programId] null = kabar umum; [terbitPada] bawaannya [mulai].
Kabar infoKabar(String id, {DateTime? mulai, DateTime? terbitPada, bool popup = true, String? programId}) => Kabar(
  id: id,
  programId: programId,
  judul: 'Info $id',
  isi: 'Isi $id',
  popup: popup,
  mulai: mulai ?? DateTime.utc(2027, 3, 25),
  status: StatusKabar.terbit,
  terbitPada: terbitPada ?? mulai ?? DateTime.utc(2027, 3, 25),
);

/// Kabar formulir terbit di program contoh.
Kabar formulirKabar(String id, {DateTime? mulai, DateTime? terbitPada, bool popup = true, int jumlahJawaban = 0}) => Kabar(
  id: id,
  programId: idProgramContoh,
  judul: 'Formulir $id',
  isi: 'Isi formulir $id',
  jenis: JenisKabar.formulir,
  popup: popup,
  mulai: mulai ?? DateTime.utc(2027, 3, 25),
  status: StatusKabar.terbit,
  formulir: formulirKabarContoh,
  jumlahJawaban: jumlahJawaban,
  terbitPada: terbitPada,
);

/// Jawaban milik peserta contoh untuk kabar [kabarId].
JawabanKabar jawabanKabar(String kabarId, {Map<String, IsianKabar> isian = const {}}) =>
    JawabanKabar(id: '${kabarId}_$uidPesertaContoh', uid: uidPesertaContoh, kabarId: kabarId, isian: isian);
