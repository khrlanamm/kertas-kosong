/**
 * Bagian halaman yang berubah menurut tanggal. Situs ini statis, jadi semuanya dihitung ulang di browser:
 * - [data-tampil-mulai] / [data-tampil-sampai]  blok yang hanya tampil pada rentang waktu tertentu
 * - [data-daftar]                               tombol dan kartu daftar: belum dibuka, dibuka, kuota penuh, ditutup
 * - [data-status-kegiatan]                      label "Akan datang", "Hari ini", "Berlangsung", "Selesai"
 * - [data-kegiatan]                             urutan kartu kegiatan, dan pembagian mendatang/berlalu di /kegiatan
 *
 * Dihitung lagi saat tab dibuka kembali, karena HP sering menyimpan halaman berhari-hari.
 */
import { statusDaftar, tampilanDaftar } from "../lib/daftar";
import { bandingkanKegiatan, labelStatus, sedangTampil, statusKegiatan } from "../lib/waktu";

function perbaruiBlok(kini: number) {
  document.querySelectorAll<HTMLElement>("[data-tampil-mulai], [data-tampil-sampai]").forEach((el) => {
    el.hidden = !sedangTampil({ mulai: el.dataset.tampilMulai, sampai: el.dataset.tampilSampai }, kini);
  });
}

function perbaruiDaftar(kini: number) {
  document.querySelectorAll<HTMLElement>("[data-daftar]").forEach((el) => {
    const { buka = "", tutup = "", lokasiSampai, ajakan = "Daftar", formulir = "", portal = "" } = el.dataset;
    const jadwal = { buka, tutup, lokasiSampai, penuh: "penuh" in el.dataset };
    const status = statusDaftar(jadwal, kini);
    if (el.dataset.status === status) return;
    el.dataset.status = status;
    const t = tampilanDaftar(status, jadwal, ajakan);
    const isi = (pemilih: string, teks: string) => el.querySelectorAll(pemilih).forEach((x) => (x.textContent = teks));
    isi("[data-daftar-teks]", t.tombol);
    isi("[data-daftar-lencana]", t.lencana);
    isi("[data-daftar-catatan]", t.catatan);
    isi("[data-daftar-masa]", t.masa);
    el.querySelectorAll<HTMLAnchorElement>("[data-daftar-tautan]").forEach((a) => (a.href = t.tujuan === "portal" ? portal : formulir));
    el.querySelectorAll("[data-daftar-tombol]").forEach((b) => {
      b.classList.toggle("tombol-utama", t.utama);
      b.classList.toggle("tombol-kedua", !t.utama);
    });
  });
}

function perbaruiStatusKegiatan(kini: number) {
  document.querySelectorAll<HTMLElement>("[data-status-kegiatan]").forEach((el) => {
    const status = statusKegiatan(Date.parse(el.dataset.mulai ?? ""), Date.parse(el.dataset.akhir ?? ""), kini);
    if (el.dataset.statusKegiatan === status) return;
    const lama = labelStatus[el.dataset.statusKegiatan as keyof typeof labelStatus];
    const [label, kelas] = labelStatus[status];
    if (lama) el.classList.remove(...lama[1].split(" "));
    el.classList.add(...kelas.split(" "));
    el.textContent = label;
    el.dataset.statusKegiatan = status;
  });
}

/** Kartu di dalam satu [data-kegiatan] diurutkan ulang. Bila ada [data-kegiatan-lalu], kartu yang sudah selesai pindah ke sana. */
function perbaruiUrutan(kini: number) {
  const waktu = (el: HTMLElement) => ({ mulai: Date.parse(el.dataset.mulai ?? ""), akhir: Date.parse(el.dataset.akhir ?? "") });
  document.querySelectorAll<HTMLElement>("[data-kegiatan]").forEach((akar) => {
    const lalu = document.querySelector<HTMLElement>("[data-kegiatan-lalu]");
    const kartu = [...akar.querySelectorAll<HTMLElement>("[data-kartu-kegiatan]"), ...(lalu?.querySelectorAll<HTMLElement>("[data-kartu-kegiatan]") ?? [])];
    const urut = [...kartu].sort((a, b) => bandingkanKegiatan(waktu(a), waktu(b), kini));
    const tujuan = (el: HTMLElement) => (lalu && kini >= waktu(el).akhir ? lalu : akar);
    if (urut.some((el, i) => el !== kartu[i] || el.parentElement !== tujuan(el))) urut.forEach((el) => tujuan(el).append(el));
    const bagian = akar.closest<HTMLElement>("[data-kegiatan-bagian]");
    if (bagian) bagian.hidden = akar.childElementCount === 0;
  });
}

function perbarui() {
  const kini = Date.now();
  perbaruiBlok(kini);
  perbaruiDaftar(kini);
  perbaruiStatusKegiatan(kini);
  perbaruiUrutan(kini);
}

perbarui();
document.addEventListener("visibilitychange", () => {
  if (!document.hidden) perbarui();
});
addEventListener("pageshow", (e) => {
  if (e.persisted) perbarui();
});
