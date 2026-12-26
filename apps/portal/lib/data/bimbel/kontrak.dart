// BERKAS HASIL GENERASI. JANGAN DIEDIT TANGAN.
// Sumber: functions/src/bimbel/skema.ts (kontrak program bimbel versi 1.2, docs/program-bimbel.md).
// Perbarui dengan: cd functions && npm run kontrak:dart
// Tes paritas functions/test/unit/kontrak.test.mjs memastikan berkas ini sama dengan hasil generator.

/// Satu query klien yang diizinkan. `filter` berbentuk `kolom op`, `urutan` berbentuk `kolom asc|desc`,
/// `indeks` berisi komposit yang dibutuhkan (`kolom:ASC|DESC` dipisah koma) atau kosong.
typedef KueriKlien = ({String id, String jalur, List<String> filter, List<String> urutan, int limit, String indeks});

typedef MapelBawaan = ({String id, String nama, String singkatan});

abstract final class Kontrak {
  // ------------------------------------------------------------------------------------------
  // Versi
  // ------------------------------------------------------------------------------------------
  static const String versi = r'1.2';
  static const String versiKebijakan = r'2026-12-08';

  // ------------------------------------------------------------------------------------------
  // Nama koleksi
  // ------------------------------------------------------------------------------------------
  static const String koleksiPengguna = r'pengguna';
  static const String koleksiUjian = r'ujian';
  static const String koleksiProgram = r'program';
  static const String koleksiKeanggotaan = r'keanggotaan';
  static const String koleksiBankSoal = r'bank_soal';
  static const String koleksiAlumni = r'alumni';
  static const String koleksiKabar = r'kabar';
  static const String koleksiBacaanKabar = r'bacaanKabar';
  static const String koleksiKonsultasiSeminar = r'konsultasiSeminar';
  static const String koleksiSertifikat = r'sertifikat';
  static const String koleksiBerkasSertifikat = r'berkasSertifikat';
  static const String koleksiVerifikasi = r'verifikasi';
  static const String koleksiAkunDihapus = r'akunDihapus';
  static const String koleksiPendaftar = r'pendaftar';
  static const String koleksiCatatanInternal = r'catatanInternal';
  static const String koleksiSlot = r'slot';
  static const String koleksiPertemuan = r'pertemuan';
  static const String koleksiMeet = r'meet';
  static const String koleksiMateri = r'materi';
  static const String koleksiAbsen = r'absen';
  static const String koleksiSkor = r'skor';
  static const String koleksiKoreksi = r'koreksi';
  static const String koleksiAbstrak = r'abstrak';
  static const String koleksiKampanye = r'kampanye';
  static const String koleksiHadiah = r'hadiah';
  static const String koleksiJawaban = r'jawaban';
  static const String koleksiRahasia = r'rahasia';
  static const String koleksiCoba = r'coba';
  static const String dokumenKunci = r'kunci';
  static const List<String> daftarKoleksiAnakProgram = [r'pendaftar', r'catatanInternal', r'slot', r'pertemuan', r'meet', r'materi', r'absen', r'skor', r'koreksi', r'abstrak', r'kampanye', r'hadiah', r'kabar', r'jawaban'];
  static const List<String> daftarKoleksiAnakPertemuan = [r'rahasia', r'coba'];
  static const List<String> daftarKoleksiLama = [r'rekaman', r'kehadiran', r'jadwal_tryout', r'tautan_penting', r'tryout'];

  // ------------------------------------------------------------------------------------------
  // Nama callable dan aksi
  // ------------------------------------------------------------------------------------------
  static const String callableKelolaProgram = r'kelolaProgram';
  static const String callableHapusProgram = r'hapusProgram';
  static const String callableKelolaPendaftar = r'kelolaPendaftar';
  static const String callableKelolaPresensi = r'kelolaPresensi';
  static const String callableHitungUlangSkor = r'hitungUlangSkor';
  static const String callableKodeAbsen = r'kodeAbsen';
  static const String callableAbsen = r'absen';
  static const String callableKelolaAbstrak = r'kelolaAbstrak';
  static const String callableKelolaBankSoal = r'kelolaBankSoal';
  static const String callableAmbilFoto = r'ambilFoto';
  static const String callableKeluarProgram = r'keluarProgram';
  static const String callableWaktuServer = r'waktuServer';
  static const String callableKelolaKabar = r'kelolaKabar';
  static const String callableDaftarProgram = r'daftarProgram';
  static const String callableBatalDaftarProgram = r'batalDaftarProgram';
  static const String callableHapusPendaftarProgram = r'hapusPendaftarProgram';
  static const String callableHapusAkunSaya = r'hapusAkunSaya';
  static const String aksiKelolaProgramSimpan = r'simpan';
  static const String aksiKelolaProgramSalin = r'salin';
  static const String aksiKelolaProgramPratinjauHapus = r'pratinjauHapus';
  static const String aksiKelolaProgramBuatPertemuan = r'buatPertemuan';
  static const String aksiKelolaProgramAturJadwal = r'aturJadwal';
  static const String aksiKelolaProgramKesiapan = r'kesiapan';
  static const String aksiKelolaProgramIsiDataUji = r'isiDataUji';
  static const String aksiKelolaProgramTurunkanRekaman = r'turunkanRekaman';
  static const List<String> daftarAksiKelolaProgram = [r'simpan', r'salin', r'pratinjauHapus', r'buatPertemuan', r'aturJadwal', r'kesiapan', r'isiDataUji', r'turunkanRekaman'];
  static const String aksiKelolaPendaftarPutuskan = r'putuskan';
  static const String aksiKelolaPendaftarBagiKelas = r'bagiKelas';
  static const String aksiKelolaPendaftarHapus = r'hapus';
  static const String aksiKelolaPendaftarAturSlot = r'aturSlot';
  static const List<String> daftarAksiKelolaPendaftar = [r'putuskan', r'bagiKelas', r'hapus', r'aturSlot'];
  static const String aksiKelolaPresensiBuka = r'buka';
  static const String aksiKelolaPresensiTutup = r'tutup';
  static const String aksiKelolaPresensiBonus = r'bonus';
  static const String aksiKelolaPresensiManual = r'manual';
  static const String aksiKelolaPresensiHapusHadir = r'hapusHadir';
  static const String aksiKelolaPresensiCariPeserta = r'cariPeserta';
  static const String aksiKelolaPresensiKoreksi = r'koreksi';
  static const String aksiKelolaPresensiResetCoba = r'resetCoba';
  static const String aksiKelolaPresensiBukaSeminar = r'bukaSeminar';
  static const String aksiKelolaPresensiTutupSeminar = r'tutupSeminar';
  static const String aksiKelolaPresensiHadirSeminar = r'hadirSeminar';
  static const String aksiKelolaPresensiHapusHadirSeminar = r'hapusHadirSeminar';
  static const String aksiKelolaPresensiKampanyeSimpan = r'kampanyeSimpan';
  static const String aksiKelolaPresensiHadiahAtur = r'hadiahAtur';
  static const String aksiKelolaPresensiKampanyeBatal = r'kampanyeBatal';
  static const String aksiKelolaPresensiGeserJadwal = r'geserJadwal';
  static const List<String> daftarAksiKelolaPresensi = [r'buka', r'tutup', r'bonus', r'manual', r'hapusHadir', r'cariPeserta', r'koreksi', r'resetCoba', r'bukaSeminar', r'tutupSeminar', r'hadirSeminar', r'hapusHadirSeminar', r'kampanyeSimpan', r'hadiahAtur', r'kampanyeBatal', r'geserJadwal'];
  static const String aksiKelolaAbstrakKirim = r'kirim';
  static const String aksiKelolaAbstrakTinjau = r'tinjau';
  static const List<String> daftarAksiKelolaAbstrak = [r'kirim', r'tinjau'];
  static const String aksiKelolaBankSoalSalinKeTryout = r'salinKeTryout';
  static const List<String> daftarAksiKelolaBankSoal = [r'salinKeTryout'];
  static const String aksiKelolaKabarSimpan = r'simpan';
  static const String aksiKelolaKabarTerbit = r'terbit';
  static const String aksiKelolaKabarTarik = r'tarik';
  static const String aksiKelolaKabarHapus = r'hapus';
  static const String aksiKelolaKabarHasil = r'hasil';
  static const String aksiKelolaKabarAmbilBerkasJawaban = r'ambilBerkasJawaban';
  static const String aksiKelolaKabarPenerimaanSimpan = r'penerimaanSimpan';
  static const String aksiKelolaKabarJawab = r'jawab';
  static const String aksiKelolaKabarAmbilBerkas = r'ambilBerkas';
  static const String aksiKelolaKabarSertifikatCalon = r'sertifikatCalon';
  static const String aksiKelolaKabarSertifikatSiapkan = r'sertifikatSiapkan';
  static const String aksiKelolaKabarSertifikatUbah = r'sertifikatUbah';
  static const String aksiKelolaKabarSertifikatTautan = r'sertifikatTautan';
  static const String aksiKelolaKabarSertifikatCabut = r'sertifikatCabut';
  static const String aksiKelolaKabarSertifikatDaftar = r'sertifikatDaftar';
  static const String aksiKelolaKabarSertifikatTambahan = r'sertifikatTambahan';
  static const String aksiKelolaKabarSertifikatSambung = r'sertifikatSambung';
  static const String aksiKelolaKabarSertifikatHapus = r'sertifikatHapus';
  static const String aksiKelolaKabarSertifikatBuka = r'sertifikatBuka';
  static const List<String> daftarAksiKelolaKabar = [r'simpan', r'terbit', r'tarik', r'hapus', r'hasil', r'ambilBerkasJawaban', r'penerimaanSimpan', r'jawab', r'ambilBerkas', r'sertifikatCalon', r'sertifikatSiapkan', r'sertifikatUbah', r'sertifikatTautan', r'sertifikatCabut', r'sertifikatDaftar', r'sertifikatTambahan', r'sertifikatSambung', r'sertifikatHapus', r'sertifikatBuka'];
  static const String aksiAmbilFotoAkun = r'akun';
  static const String aksiAmbilFotoAkunSimpan = r'akunSimpan';
  static const String aksiAmbilFotoJawaban = r'jawaban';
  static const String aksiAmbilFotoAkunAdmin = r'akunAdmin';
  static const String aksiAmbilFotoLaporGagal = r'laporGagal';
  static const List<String> daftarAksiAmbilFoto = [r'akun', r'akunSimpan', r'jawaban', r'akunAdmin', r'laporGagal'];

  // ------------------------------------------------------------------------------------------
  // Enum (nilai teks yang disimpan)
  // ------------------------------------------------------------------------------------------
  static const String peranPeserta = r'peserta';
  static const String peranTentor = r'tentor';
  static const String peranFasilitator = r'fasilitator';
  static const List<String> daftarPeran = [r'peserta', r'tentor', r'fasilitator'];
  static const String jenisProgramSeminar = r'seminar';
  static const String jenisProgramBimbel = r'bimbel';
  static const List<String> daftarJenisProgram = [r'seminar', r'bimbel'];
  static const String statusProgramDraf = r'draf';
  static const String statusProgramTerbit = r'terbit';
  static const String statusProgramSelesai = r'selesai';
  static const String statusProgramDihapus = r'dihapus';
  static const List<String> daftarStatusProgram = [r'draf', r'terbit', r'selesai', r'dihapus'];
  static const String statusPendaftarMenunggu = r'menunggu';
  static const String statusPendaftarDiterima = r'diterima';
  static const String statusPendaftarDitolak = r'ditolak';
  static const List<String> daftarStatusPendaftar = [r'menunggu', r'diterima', r'ditolak'];
  static const String statusKeanggotaanMenunggu = r'menunggu';
  static const String statusKeanggotaanDiterima = r'diterima';
  static const List<String> daftarStatusKeanggotaan = [r'menunggu', r'diterima'];
  static const String statusAbstrakDiajukan = r'diajukan';
  static const String statusAbstrakDiterima = r'diterima';
  static const String statusAbstrakDitolak = r'ditolak';
  static const List<String> daftarStatusAbstrak = [r'diajukan', r'diterima', r'ditolak'];
  static const String statusKampanyeAktif = r'aktif';
  static const String statusKampanyeDibatalkan = r'dibatalkan';
  static const List<String> daftarStatusKampanye = [r'aktif', r'dibatalkan'];
  static const String statusBankDraf = r'draf';
  static const String statusBankDiajukan = r'diajukan';
  static const String statusBankPerluRevisi = r'perlu_revisi';
  static const String statusBankDisetujui = r'disetujui';
  static const List<String> daftarStatusBank = [r'draf', r'diajukan', r'perlu_revisi', r'disetujui'];
  static const String tampilNamaSingkat = r'singkat';
  static const String tampilNamaLengkap = r'lengkap';
  static const List<String> daftarTampilNama = [r'singkat', r'lengkap'];
  static const String seleksiManual = r'manual';
  static const String seleksiOtomatis = r'otomatis';
  static const List<String> daftarSeleksi = [r'manual', r'otomatis'];
  static const String jenisMateriTautan = r'tautan';
  static const String jenisMateriBerkas = r'berkas';
  static const String jenisMateriCatatan = r'catatan';
  static const List<String> daftarJenisMateri = [r'tautan', r'berkas', r'catatan'];
  static const String statusAbsenBerhasil = r'berhasil';
  static const String statusAbsenSudahAbsen = r'sudahAbsen';
  static const List<String> daftarStatusAbsen = [r'berhasil', r'sudahAbsen'];
  static const String alasanAbsenProgramTidakAktif = r'programTidakAktif';
  static const String alasanAbsenBukanAnggota = r'bukanAnggota';
  static const String alasanAbsenBukanPeserta = r'bukanPeserta';
  static const String alasanAbsenBelumDapatKelas = r'belumDapatKelas';
  static const String alasanAbsenAbsenTutup = r'absenTutup';
  static const String alasanAbsenTerlaluBanyak = r'terlaluBanyak';
  static const String alasanAbsenTerkunci = r'terkunci';
  static const String alasanAbsenKodeTidakValid = r'kodeTidakValid';
  static const String alasanAbsenAbstrakDiterima = r'abstrakDiterima';
  static const String alasanAbsenBelumDaftar = r'belumDaftar';
  static const String alasanAbsenBelumDiterima = r'belumDiterima';
  static const List<String> daftarAlasanAbsen = [r'programTidakAktif', r'bukanAnggota', r'bukanPeserta', r'belumDapatKelas', r'absenTutup', r'terlaluBanyak', r'terkunci', r'kodeTidakValid', r'abstrakDiterima', r'belumDaftar', r'belumDiterima'];
  static const String caraHadirQr = r'qr';
  static const String caraHadirKode = r'kode';
  static const String caraHadirManual = r'manual';
  static const List<String> daftarCaraHadir = [r'qr', r'kode', r'manual'];
  static const String tipeSoalPg = r'pg';
  static const String tipeSoalPgk = r'pgk';
  static const String tipeSoalBs = r'bs';
  static const String tipeSoalIsian = r'isian';
  static const List<String> daftarTipeSoal = [r'pg', r'pgk', r'bs', r'isian'];
  static const String tahapKesiapanTerbit = r'terbit';
  static const String tahapKesiapanBukaPendaftaran = r'bukaPendaftaran';
  static const String tahapKesiapanMulaiKelas = r'mulaiKelas';
  static const List<String> daftarTahapKesiapan = [r'terbit', r'bukaPendaftaran', r'mulaiKelas'];
  static const String jenisBentrokKelas = r'kelas';
  static const String jenisBentrokOrang = r'orang';
  static const List<String> daftarJenisBentrok = [r'kelas', r'orang'];
  static const String olehPeranAdmin = r'admin';
  static const String olehPeranFasilitator = r'fasilitator';
  static const List<String> daftarOlehPeran = [r'admin', r'fasilitator'];
  static const String jenjangSma = r'sma';
  static const String jenjangGapYear = r'gapYear';
  static const String jenjangS1 = r's1';
  static const String jenjangS2 = r's2';
  static const List<String> daftarJenjang = [r'sma', r'gapYear', r's1', r's2'];
  static const String kelasSmaX = r'X';
  static const String kelasSmaXI = r'XI';
  static const String kelasSmaXII = r'XII';
  static const List<String> daftarKelasSma = [r'X', r'XI', r'XII'];
  static const String jenisKelaminLakiLaki = r'lakiLaki';
  static const String jenisKelaminPerempuan = r'perempuan';
  static const List<String> daftarJenisKelamin = [r'lakiLaki', r'perempuan'];
  static const String jenisTautanMeet = r'meet';
  static const String jenisTautanRekaman = r'rekaman';
  static const String jenisTautanMateri = r'materi';
  static const List<String> daftarJenisTautan = [r'meet', r'rekaman', r'materi'];
  static const String tahapFotoPilih = r'pilih';
  static const String tahapFotoPotong = r'potong';
  static const String tahapFotoKirim = r'kirim';
  static const List<String> daftarTahapFoto = [r'pilih', r'potong', r'kirim'];
  static const String statusKabarDraf = r'draf';
  static const String statusKabarTerbit = r'terbit';
  static const String statusKabarDitarik = r'ditarik';
  static const List<String> daftarStatusKabar = [r'draf', r'terbit', r'ditarik'];
  static const String jenisKabarInfo = r'info';
  static const String jenisKabarFormulir = r'formulir';
  static const List<String> daftarJenisKabar = [r'info', r'formulir'];
  static const String jenisPertanyaanKabarPilihan = r'pilihan';
  static const String jenisPertanyaanKabarTeks = r'teks';
  static const String jenisPertanyaanKabarBerkas = r'berkas';
  static const List<String> daftarJenisPertanyaanKabar = [r'pilihan', r'teks', r'berkas'];
  static const String jenisPertanyaanPendaftaranPilihan = r'pilihan';
  static const String jenisPertanyaanPendaftaranTeks = r'teks';
  static const String jenisPertanyaanPendaftaranBerkas = r'berkas';
  static const String jenisPertanyaanPendaftaranGambar = r'gambar';
  static const List<String> daftarJenisPertanyaanPendaftaran = [r'pilihan', r'teks', r'berkas', r'gambar'];
  static const String sumberKabarAdmin = r'admin';
  static const String sumberKabarJadwal = r'jadwal';
  static const String sumberKabarPenerimaan = r'penerimaan';
  static const List<String> daftarSumberKabar = [r'admin', r'jadwal', r'penerimaan'];
  static const String statusSertifikatAktif = r'aktif';
  static const String statusSertifikatDicabut = r'dicabut';
  static const List<String> daftarStatusSertifikat = [r'aktif', r'dicabut'];
  static const String jenisVerifikasiSertifikat = r'sertifikat';
  static const String jenisVerifikasiSurat = r'surat';
  static const List<String> daftarJenisVerifikasi = [r'sertifikat', r'surat'];
  static const String alasanSertifikatDicabut = r'dicabut';
  static const String alasanSertifikatBelumTerbuka = r'belumTerbuka';
  static const String alasanSertifikatBelumAdaBerkas = r'belumAdaBerkas';
  static const String alasanSertifikatSurvei = r'survei';
  static const List<String> daftarAlasanSertifikat = [r'dicabut', r'belumTerbuka', r'belumAdaBerkas', r'survei'];
  static const String alasanLewatSertifikatBukanAnggota = r'bukanAnggota';
  static const String alasanLewatSertifikatBelumHadir = r'belumHadir';
  static const String alasanLewatSertifikatSudahAda = r'sudahAda';
  static const String alasanLewatSertifikatNomorDipakai = r'nomorDipakai';
  static const String alasanLewatSertifikatTidakAda = r'tidakAda';
  static const String alasanLewatSertifikatDicabut = r'dicabut';
  static const List<String> daftarAlasanLewatSertifikat = [r'bukanAnggota', r'belumHadir', r'sudahAda', r'nomorDipakai', r'tidakAda', r'dicabut'];

  // ------------------------------------------------------------------------------------------
  // Batas dan angka
  // ------------------------------------------------------------------------------------------
  static const int batasIdKelasMaks = 10;
  static const int batasIdMapelMaks = 12;
  static const int batasMapelNamaMaks = 100;
  static const int batasMapelSingkatanMaks = 12;
  static const int batasFaseNamaMaks = 60;
  static const int batasKelasMaks = 4;
  static const int batasMapelMaks = 10;
  static const int batasPertemuanProgramMaks = 100;
  static const int batasSlotProgramMaks = 40;
  static const int batasIdDokumenMaks = 128;
  static const int batasFaseMin = 1;
  static const int batasFaseMaks = 12;
  static const int batasJudulProgramMin = 1;
  static const int batasJudulProgramMaks = 120;
  static const int batasDeskripsiMaks = 5000;
  static const int batasPanduanMaks = 5000;
  static const int batasInfoPendaftaranMaks = 5000;
  static const int batasInstagramMaks = 30;
  static const int batasKuotaMin = 1;
  static const int batasKuotaMaks = 300;
  static const int batasPendaftaranPertanyaanMaks = 15;
  static const int batasPendaftaranBerkasMaks = 5;
  static const int batasPendaftaranKeteranganMaks = 2000;
  static const int batasPendaftaranOpsiMaks = 20;
  static const int batasPendaftaranTeksMaks = 3000;
  static const int batasPendaftaranBerkasTotalByte = 8388608;
  static const int batasBerakhirMinHari = 7;
  static const int batasBukaAbsenSebelumMenit = 60;
  static const int batasBukaAbsenSesudahMenit = 180;
  static const int batasDurasiPertemuanMinMenit = 15;
  static const int batasDurasiPertemuanMaksMenit = 360;
  static const int batasKodeGagalBeruntunKunci = 5;
  static const int batasKodeKunciMenit = 5;
  static const int batasKodeJumlahKunciMenetap = 3;
  static const int batasKodeTebakanMaks = 15;
  static const int batasKodeDigit = 6;
  static const int batasTokenPanjang = 16;
  static const int batasKodeBerlakuDepan = 5;
  static const int batasAbsenSeminarMenit = 240;
  static const int batasAlamatMin = 5;
  static const int batasAlamatMaks = 300;
  static const int batasAbstrakMin = 100;
  static const int batasAbstrakMaks = 1500;
  static const int batasTautanMaks = 500;
  static const int batasCatatanPertemuanMaks = 1000;
  static const int batasJudulPertemuanMaks = 120;
  static const int batasMateriPerPertemuanMaks = 20;
  static const int batasMateriJudulMin = 1;
  static const int batasMateriJudulMaks = 120;
  static const int batasMateriTeksMaks = 5000;
  static const int batasMateriUrlMaks = 500;
  static const int batasMateriNamaMaks = 200;
  static const int batasMateriTipeMaks = 100;
  static const int batasMateriUkuranMaksByte = 20971520;
  static const int batasFotoMaksByte = 1572864;
  static const int batasAmbilFotoMaksByte = 2097152;
  static const int batasCatatanAdminMaks = 500;
  static const int batasCatatanInternalMaks = 2000;
  static const int batasCatatanAbstrakMaks = 1000;
  static const int batasKoreksiDeltaMaks = 1000;
  static const int batasKoreksiAlasanMin = 3;
  static const int batasKoreksiAlasanMaks = 200;
  static const int batasKampanyeJudulMin = 3;
  static const int batasKampanyeJudulMaks = 100;
  static const int batasKampanyeKeteranganMaks = 500;
  static const int batasHadiahPoinMaks = 1000;
  static const int batasHadiahCatatanMaks = 100;
  static const int batasHadiahDaftarMaks = 100;
  static const int batasGeserAlasanMin = 5;
  static const int batasGeserAlasanMaks = 200;
  static const int batasRiwayatJadwalMaks = 20;
  static const int batasFotoAkunPendaftarMaks = 20;
  static const int batasFotoAkunAdminUidMaks = 10;
  static const int batasPendaftarSemuaMaks = 5000;
  static const int batasPendaftarAktifMaks = 3000;
  static const int batasFotoAkunAdminTotalMaksByte = 6291456;
  static const int batasLaporFotoUkuranMaksByte = 1073741824;
  static const int batasLaporFotoPercobaanMaks = 10;
  static const int batasLaporFotoLamaMaksMs = 600000;
  static const int batasLaporFotoTundaMaksMs = 604800000;
  static const int batasLimitDaftar300 = 300;
  static const int batasLimitDaftar100 = 100;
  static const int batasLimitPertemuan = 100;
  static const int batasLimitSlot = 40;
  static const int batasLimitMeet = 100;
  static const int batasPutuskanMaks = 300;
  static const int batasAturJadwalMaks = 100;
  static const int batasAturSlotMin = 1;
  static const int batasAturSlotMaks = 40;
  static const int batasBonusDaftarMaks = 100;
  static const int batasBonusPotonganTransaksi = 20;
  static const int batasCariPesertaKueriMin = 2;
  static const int batasCariPesertaHasilMaks = 20;
  static const int batasHitungUlangHalaman = 40;
  static const int batasSalinKeTryoutMaks = 100;
  static const int batasIsiDataUjiMaks = 300;
  static const int batasUsiaDewasa = 18;
  static const int batasUsiaPesertaMin = 12;
  static const int batasUsiaPesertaMaks = 80;
  static const int batasAngkatanMin = 1980;
  static const int batasNamaMaks = 100;
  static const int batasSekolahMaks = 150;
  static const int batasKotaMaks = 100;
  static const int batasProvinsiMaks = 100;
  static const int batasNegaraMaks = 100;
  static const int batasKampusMaks = 150;
  static const int batasFakultasMaks = 150;
  static const int batasProdiMaks = 150;
  static const int batasMinatTeksMaks = 100;
  static const int batasMinatMin = 1;
  static const int batasMinatMaks = 3;
  static const int batasPilihanMapelMin = 1;
  static const int batasPilihanMapelMaks = 3;
  static const int batasPengalamanMaks = 1000;
  static const int batasBankTeksMaks = 5000;
  static const int batasBankOpsiMaks = 1000;
  static const int batasBankPembahasanMaks = 5000;
  static const int batasBankDipakaiDiMaks = 500;
  static const int batasAlumniTeksMaks = 150;
  static const int batasAlumniLabelMaks = 80;
  static const int batasAlumniEmailMaks = 120;
  static const int batasAlumniFotoUrlMaks = 1000;
  static const int batasAlumniFotoMaksByte = 1048576;
  static const int batasAlumniFotoSisiMaks = 1080;
  static const int batasLimitAlumni = 300;
  static const int batasLimitBankSoal = 1000;
  static const int batasKabarJudulMin = 3;
  static const int batasKabarJudulMaks = 120;
  static const int batasKabarIsiMaks = 5000;
  static const int batasKabarPertanyaanMaks = 20;
  static const int batasKabarLabelMaks = 200;
  static const int batasKabarKeteranganMaks = 300;
  static const int batasKabarOpsiMin = 2;
  static const int batasKabarOpsiMaks = 10;
  static const int batasKabarOpsiLabelMaks = 100;
  static const int batasKabarTeksMaks = 2000;
  static const int batasKabarLabelKonfirmasiMaks = 40;
  static const int batasKabarTeksBawaan = 300;
  static const int batasKabarBerkasMaks = 2;
  static const int batasJawabanBerkasMaksByte = 2097152;
  static const int batasJawabanBerkasNamaMaks = 200;
  static const int batasBacaanDikonfirmasiMaks = 200;
  static const int batasLimitKabar = 100;
  static const int batasLimitKabarAdmin = 200;
  static const int batasLimitJawabanSaya = 100;
  static const int batasLimitJawabanKabar = 900;
  static const int batasSertifikatKodePanjang = 12;
  static const int batasSertifikatNomorMaks = 60;
  static const int batasSertifikatTemplatMaks = 50;
  static const int batasSertifikatNomorDigit = 3;
  static const int batasSertifikatNamaMaks = 100;
  static const int batasSertifikatPeranLabelMaks = 60;
  static const int batasSertifikatKeteranganMaks = 200;
  static const int batasSertifikatPeriodeMaks = 200;
  static const int batasSuratLampiranMaks = 100;
  static const int batasSuratPenandaTanganMaks = 300;
  static const int batasSertifikatAlasanMin = 5;
  static const int batasSertifikatAlasanMaks = 200;
  static const int batasSertifikatSiapkanMaks = 100;
  static const int batasSertifikatTautanMaks = 300;
  static const int batasLimitSertifikatSaya = 50;
  static const int batasLimitSertifikatProgram = 1000;
  static const int poinBawaanHadir = 10;
  static const int poinBawaanLintasKelas = 0;
  static const int poinBawaanBonusMaks = 5;
  static const int poinBawaanKodeDetik = 60;
  static const int poinBawaanAbsenMenit = 120;
  static const int poinBawaanAbstrak = 5;
  static const int poinBawaanAbstrakHari = 14;
  static const int poinRentangHadirMin = 0;
  static const int poinRentangHadirMaks = 100;
  static const int poinRentangLintasKelasMin = 0;
  static const int poinRentangLintasKelasMaks = 100;
  static const int poinRentangBonusMaksMin = 0;
  static const int poinRentangBonusMaksMaks = 50;
  static const int poinRentangKodeDetikMin = 20;
  static const int poinRentangKodeDetikMaks = 300;
  static const int poinRentangAbsenMenitMin = 15;
  static const int poinRentangAbsenMenitMaks = 480;
  static const int poinRentangAbstrakMin = 0;
  static const int poinRentangAbstrakMaks = 100;
  static const int poinRentangAbstrakHariMin = 1;
  static const int poinRentangAbstrakHariMaks = 60;
  static const int retensiRekamanBulan = 12;
  static const int retensiDataPesertaBulan = 24;

  // ------------------------------------------------------------------------------------------
  // Tipe berkas jawaban formulir kabar (dideteksi server dari tanda tangan byte)
  // ------------------------------------------------------------------------------------------
  static const List<String> daftarTipeBerkasJawaban = [r'application/pdf', r'image/jpeg', r'image/png', r'image/webp'];

  // ------------------------------------------------------------------------------------------
  // Pola (regex sebagai teks; kunci berakhiran AbaikanKapital dipakai dengan caseSensitive: false)
  // ------------------------------------------------------------------------------------------
  static const String polaIdKelas = r'^[A-Za-z0-9]{1,10}$';
  static const String polaIdMapel = r'^[a-z0-9]{1,12}$';
  static const String polaIdPertanyaan = r'^[a-z0-9]{1,12}$';
  static const String polaUrlIlustrasi = r'^https?://[^/]+/v0/b/[^/]+/o/pertanyaan%2F[A-Za-z0-9_-]+%2F[A-Za-z0-9._-]+(\?.*)?$';
  static const String polaIdDokumenAman = r'^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$';
  static const String polaIdPertemuan = r'^([A-Za-z0-9]{1,10})_([a-z0-9]{1,12})_([0-9]{1,2})$';
  static const String polaIdKampanye = r'^[A-Za-z0-9][A-Za-z0-9-]{0,59}$';
  static const String polaIdKabar = r'^[A-Za-z0-9][A-Za-z0-9-]{0,59}$';
  static const String polaKunciBacaanKabar = r'^(_|[A-Za-z0-9][A-Za-z0-9_-]{0,127})/[A-Za-z0-9][A-Za-z0-9-]{0,59}(@[0-9]{1,12})?$';
  static const String polaTanggalWib = r'^\d{4}-\d{2}-\d{2}$';
  static const String polaNoHp = r'^08\d{7,12}$';
  static const String polaNoHpProfil = r'^(08\d{7,12}|\+[1-9]\d{7,14})$';
  static const String polaKodePos = r'^\d{5}$';
  static const String polaInstagramProfil = r'^(?!\.)(?!.*\.\.)(?!.*\.$)[a-z0-9._]{1,30}$';
  static const String polaVersiKebijakan = r'^\d{4}-\d{2}(-\d{2})?$';
  static const String polaToken = r'^[A-Za-z0-9_-]{16}$';
  static const String polaKode = r'^\d{6}$';
  static const String polaKunciHex = r'^[0-9a-f]{64}$';
  static const String polaAngkatan = r'^\d{4}$';
  static const String polaBerkasFotoAlumni = r'^[A-Za-z0-9_.-]{1,80}$';
  static const String polaKontakWaAlumni = r'^(08\d{7,12})?$';
  static const String polaKontakEmailAlumni = r'^([^\s@]{1,64}@[^\s@]+\.[^\s@]+)?$';
  static const String polaKontakInstagramAlumni = r'^([a-z0-9._]{1,30})?$';
  static const String polaKontakTiktokAlumni = r'^([a-z0-9._]{2,24})?$';
  static const String polaKodeSertifikat = r'^[0-9A-HJKMNP-TV-Z]{12}$';
  static const String polaNomorSertifikat = r'^[A-Za-z0-9]([A-Za-z0-9 ./_()-]*[A-Za-z0-9.)])?$';
  static const String polaTemplatNomorSertifikat = r'^[A-Za-z0-9 ./_()-]*\{n\}[A-Za-z0-9 ./_()-]*$';
  static const String polaHostTautan = r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$';
  static const String polaKarakterTautan = r'^[\x21-\x7e]+$';
  static const String polaKarakterTautanTerlarang = r'[\\"<>`]';
  static const String polaHostSemuaAngka = r'^[0-9.]+$';
  static const String polaHostPunycode = r'(^|\.)xn--';
  static const String polaTautanRapatAbaikanKapital = r'meet\.google\.com|zoom\.us/(j|wc|my)/';

  // ------------------------------------------------------------------------------------------
  // Host tautan
  // ------------------------------------------------------------------------------------------
  static const List<String> hostMeetTepat = [r'meet.google.com', r'zoom.us'];
  static const List<String> hostMeetAkhiran = [r'.zoom.us'];
  static const List<String> hostRekamanTepat = [r'drive.google.com', r'youtube.com', r'www.youtube.com', r'youtu.be'];
  static const String hostRekamanZoom = r'zoom.us';
  static const String hostRekamanZoomAwalanJalur = r'/rec/';

  // ------------------------------------------------------------------------------------------
  // Sertifikat: awalan URL verifikasi publik (URL = awalan + kode XXXX-XXXX-XXXX) dan alfabet kode
  // ------------------------------------------------------------------------------------------
  static const String urlVerifikasiSertifikat = r'https://kertas-kosong-portal.web.app/v/';
  static const String alfabetKodeSertifikat = r'0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  // ------------------------------------------------------------------------------------------
  // Perubahan program yang boleh dikirim ke kelolaProgram.simpan
  // ------------------------------------------------------------------------------------------
  static const List<String> daftarKunciPerubahanProgram = [r'judul', r'deskripsi', r'status', r'uji', r'buka', r'tutup', r'kuota', r'seleksi', r'waktuAcara', r'tempat', r'pendaftaran', r'kelas', r'mapel', r'fase', r'berakhir', r'panduan', r'poin', r'tampilNama', r'konsultasi', r'sertifikat'];

  // ------------------------------------------------------------------------------------------
  // Mapel bawaan
  // ------------------------------------------------------------------------------------------
  static const List<MapelBawaan> mapelBawaan = [
    (id: r'pu', nama: r'Penalaran Umum', singkatan: r'PU'),
    (id: r'ppu', nama: r'Pengetahuan dan Pemahaman Umum', singkatan: r'PPU'),
    (id: r'pbm', nama: r'Pemahaman Bacaan dan Menulis', singkatan: r'PBM'),
    (id: r'pk', nama: r'Pengetahuan Kuantitatif', singkatan: r'PK'),
    (id: r'lbi', nama: r'Literasi Ilmu Pengetahuan', singkatan: r'LIP'),
    (id: r'lbe', nama: r'Literasi dalam Bahasa Inggris', singkatan: r'LBE'),
    (id: r'pm', nama: r'Penalaran Matematika', singkatan: r'PM'),
  ];

  // ------------------------------------------------------------------------------------------
  // Registri query klien (satu-satunya tempat .where( dan .orderBy( Firestore boleh muncul)
  // ------------------------------------------------------------------------------------------
  static const KueriKlien kueriPertemuanProgram = (id: r'pertemuanProgram', jalur: r'program/{pid}/pertemuan', filter: [], urutan: [], limit: 100, indeks: r'');
  static const KueriKlien kueriSlotProgram = (id: r'slotProgram', jalur: r'program/{pid}/slot', filter: [], urutan: [], limit: 40, indeks: r'');
  static const KueriKlien kueriMeetProgram = (id: r'meetProgram', jalur: r'program/{pid}/meet', filter: [], urutan: [], limit: 100, indeks: r'');
  static const KueriKlien kueriMateriPertemuan = (id: r'materiPertemuan', jalur: r'program/{pid}/materi', filter: [r'pertemuanId =='], urutan: [], limit: 100, indeks: r'');
  static const KueriKlien kueriAbsenSaya = (id: r'absenSaya', jalur: r'program/{pid}/absen', filter: [r'uid =='], urutan: [], limit: 100, indeks: r'');
  static const KueriKlien kueriAbsenPertemuan = (id: r'absenPertemuan', jalur: r'program/{pid}/absen', filter: [r'pertemuanId =='], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriPeringkatSemua = (id: r'peringkatSemua', jalur: r'program/{pid}/skor', filter: [], urutan: [r'poin desc'], limit: 300, indeks: r'');
  static const KueriKlien kueriPeringkatKelas = (id: r'peringkatKelas', jalur: r'program/{pid}/skor', filter: [r'kelas =='], urutan: [r'poin desc'], limit: 300, indeks: r'kelas:ASC,poin:DESC');
  static const KueriKlien kueriKoreksiSaya = (id: r'koreksiSaya', jalur: r'program/{pid}/koreksi', filter: [r'uid =='], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriAbstrakSaya = (id: r'abstrakSaya', jalur: r'program/{pid}/abstrak', filter: [r'uid =='], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriAbstrakPertemuan = (id: r'abstrakPertemuan', jalur: r'program/{pid}/abstrak', filter: [r'pertemuanId =='], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriKampanyeProgram = (id: r'kampanyeProgram', jalur: r'program/{pid}/kampanye', filter: [], urutan: [], limit: 100, indeks: r'');
  static const KueriKlien kueriHadiahKampanye = (id: r'hadiahKampanye', jalur: r'program/{pid}/hadiah', filter: [r'kampanyeId =='], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriHadiahSaya = (id: r'hadiahSaya', jalur: r'program/{pid}/hadiah', filter: [r'uid =='], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriProgramTerbit = (id: r'programTerbit', jalur: r'program', filter: [r'status in'], urutan: [], limit: 100, indeks: r'');
  static const KueriKlien kueriProgramAdmin = (id: r'programAdmin', jalur: r'program', filter: [], urutan: [], limit: 200, indeks: r'');
  static const KueriKlien kueriAlumniSemua = (id: r'alumniSemua', jalur: r'alumni', filter: [], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriPendaftarSemuaAdmin = (id: r'pendaftarSemuaAdmin', jalur: r'pendaftar', filter: [], urutan: [], limit: 5000, indeks: r'');
  static const KueriKlien kueriPendaftarAktif = (id: r'pendaftarAktif', jalur: r'program/{pid}/pendaftar', filter: [r'status in'], urutan: [], limit: 3000, indeks: r'');
  static const KueriKlien kueriPendaftarDitolak = (id: r'pendaftarDitolak', jalur: r'program/{pid}/pendaftar', filter: [r'status =='], urutan: [], limit: 300, indeks: r'');
  static const KueriKlien kueriBankSoalSaya = (id: r'bankSoalSaya', jalur: r'bank_soal', filter: [r'penulisUid =='], urutan: [r'diperbarui desc'], limit: 300, indeks: r'penulisUid:ASC,diperbarui:DESC');
  static const KueriKlien kueriBankSoalSemua = (id: r'bankSoalSemua', jalur: r'bank_soal', filter: [], urutan: [r'diperbarui desc'], limit: 1000, indeks: r'');
  static const KueriKlien kueriBankSoalStatus = (id: r'bankSoalStatus', jalur: r'bank_soal', filter: [r'status =='], urutan: [r'diperbarui desc'], limit: 300, indeks: r'status:ASC,diperbarui:DESC');
  static const KueriKlien kueriBankSoalMapelStatus = (id: r'bankSoalMapelStatus', jalur: r'bank_soal', filter: [r'mapel ==', r'status =='], urutan: [r'diperbarui desc'], limit: 300, indeks: r'mapel:ASC,status:ASC,diperbarui:DESC');
  static const KueriKlien kueriKabarProgram = (id: r'kabarProgram', jalur: r'program/{pid}/kabar', filter: [r'status =='], urutan: [r'mulai desc'], limit: 100, indeks: r'status:ASC,mulai:DESC');
  static const KueriKlien kueriKabarUmum = (id: r'kabarUmum', jalur: r'kabar', filter: [r'status =='], urutan: [r'mulai desc'], limit: 100, indeks: r'status:ASC,mulai:DESC');
  static const KueriKlien kueriKabarProgramAdmin = (id: r'kabarProgramAdmin', jalur: r'program/{pid}/kabar', filter: [], urutan: [r'mulai desc'], limit: 100, indeks: r'');
  static const KueriKlien kueriKabarAdmin = (id: r'kabarAdmin', jalur: r'kabar', filter: [], urutan: [r'mulai desc'], limit: 200, indeks: r'');
  static const KueriKlien kueriJawabanSaya = (id: r'jawabanSaya', jalur: r'program/{pid}/jawaban', filter: [r'uid =='], urutan: [], limit: 100, indeks: r'');
  static const KueriKlien kueriJawabanKabar = (id: r'jawabanKabar', jalur: r'program/{pid}/jawaban', filter: [r'kabarId =='], urutan: [], limit: 900, indeks: r'');
  static const KueriKlien kueriSertifikatSaya = (id: r'sertifikatSaya', jalur: r'sertifikat', filter: [r'uid =='], urutan: [], limit: 50, indeks: r'');
  static const List<KueriKlien> daftarKueriKlien = [
    kueriPertemuanProgram,
    kueriSlotProgram,
    kueriMeetProgram,
    kueriMateriPertemuan,
    kueriAbsenSaya,
    kueriAbsenPertemuan,
    kueriPeringkatSemua,
    kueriPeringkatKelas,
    kueriKoreksiSaya,
    kueriAbstrakSaya,
    kueriAbstrakPertemuan,
    kueriKampanyeProgram,
    kueriHadiahKampanye,
    kueriHadiahSaya,
    kueriProgramTerbit,
    kueriProgramAdmin,
    kueriAlumniSemua,
    kueriPendaftarSemuaAdmin,
    kueriPendaftarAktif,
    kueriPendaftarDitolak,
    kueriBankSoalSaya,
    kueriBankSoalSemua,
    kueriBankSoalStatus,
    kueriBankSoalMapelStatus,
    kueriKabarProgram,
    kueriKabarUmum,
    kueriKabarProgramAdmin,
    kueriKabarAdmin,
    kueriJawabanSaya,
    kueriJawabanKabar,
    kueriSertifikatSaya,
  ];
}
