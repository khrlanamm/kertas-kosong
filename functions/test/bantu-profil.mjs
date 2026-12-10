// Profil lengkap bersama untuk tes (A-160, A-161): satu bentuk per jenjang. Tanpa Firebase, jadi dipakai tes unit dan emulator.
// Semua data palsu. `adaFoto` TIDAK disertakan: di emulator hanya server yang boleh menulisnya (unggah lewat `ambilFoto.akunSimpan`).
const S = await import("../lib/bimbel/skema.js");

const minat = [{ kampus: "Universitas Contoh", jurusan: "Teknik Informatika" }];
const s1 = { kampus: "Universitas Contoh", fakultas: "Fakultas Teknik", prodi: "Teknik Sipil", tahunMasuk: "2022" };
const s2 = { kampus: "Institut Contoh", fakultas: "Sekolah Pascasarjana", prodi: "Manajemen", tahunMasuk: "2025" };

const PENDIDIKAN = {
  sma: { jenjang: "sma", sekolah: "SMAN 1 Dukun", kelas: "XII", minat },
  gapYear: { jenjang: "gapYear", sekolah: "SMAN 1 Dukun", tahunLulus: "2025", minat },
  s1: { jenjang: "s1", s1 },
  s2: { jenjang: "s2", s1, s2 },
};

export const SEMUA_JENJANG = Object.keys(PENDIDIKAN);

/** Isi profil lengkap untuk satu jenjang (tanpa `email`, `peran`, `adaFoto`). */
export function profilLengkap(jenjang = "sma", ubah = {}) {
  return structuredClone({
    nama: "Adik Pejuang",
    noHp: "081234567890",
    instagram: "adik.pejuang",
    jenisKelamin: "perempuan",
    tanggalLahir: "2004-05-17",
    provinsi: "Jawa Timur",
    kota: "Kabupaten Gresik",
    alamat: "Jalan Contoh Nomor 1",
    kodePos: "61161",
    ...PENDIDIKAN[jenjang],
    setujuData: true,
    versiPersetujuan: S.VERSI_KEBIJAKAN,
    ...ubah,
  });
}

/** Tanggal lahir seseorang yang berusia `usia` tahun (lahir 1 Januari). */
export const lahirUsia = (usia) => `${new Date().getUTCFullYear() - usia}-01-01`;

/** Profil pendaftar di bawah 18 tahun yang sudah mencentang izin orang tua. */
export const profilAnak = (ubah = {}) => profilLengkap("sma", { tanggalLahir: lahirUsia(16), kelas: "X", setujuWali: true, ...ubah });

/** `data.setuju` yang diterima `daftarProgram` untuk jenis dan peran itu. */
export function setuju(peran = "peserta", ubah = {}) {
  const dasar = { data: true, versi: S.VERSI_KEBIJAKAN };
  if (peran === "seminar") return { ...dasar, ...ubah };
  if (peran === "peserta") return { ...dasar, rekaman: true, kontrak: true, ...ubah };
  return { ...dasar, rekaman: true, tampilTim: true, ...ubah };
}

/** `data` lengkap `daftarProgram` untuk staf. */
export const dataStaf = (ubah = {}) => ({
  pilihanMapel: ["pu"],
  pengalaman: "Pernah mengajar privat.",
  kesanggupan: true,
  setuju: setuju("tentor"),
  ...ubah,
});

/** `pendaftaran` program yang menerima semua jenjang tanpa pertanyaan tambahan. */
export function pendaftaranTerbuka(ubah = {}) {
  const jenjang = [...S.ENUM.jenjang];
  const staf = () => ({ buka: null, tutup: null, kuota: null, info: "", pertanyaan: [], jenjang: [...jenjang] });
  return { peserta: { info: "", pertanyaan: [], jenjang: [...jenjang] }, tentor: staf(), fasilitator: staf(), ...ubah };
}
