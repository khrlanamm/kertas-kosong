/**
 * Editor twibbon di halaman /twibbon/<slug>. Semua berjalan di browser: foto tidak dikirim ke mana pun.
 *
 * Kanvas berukuran asli bingkai. Urutan gambar: latar putih, foto (bisa digeser dan diperbesar), lalu bingkai.
 * Area foto dicari dari bagian bingkai yang transparan, jadi bingkai lain tidak perlu pengaturan tambahan.
 */

type Sumber = HTMLImageElement | HTMLCanvasElement;
interface Kotak {
  x: number;
  y: number;
  w: number;
  h: number;
}

/** Sisi terpanjang foto setelah diperkecil, supaya HP tidak kehabisan memori. */
const SISI_MAKS = 3000;
const ZOOM_MAKS = 4;
const KUALITAS_JPG = 0.92;

const akar = document.querySelector<HTMLElement>("[data-twibbon]");
if (akar) jalankan(akar);

function jalankan(akar: HTMLElement) {
  const ambil = <T extends Element>(nama: string) => akar.querySelector<T>(`[data-${nama}]`)!;
  const kanvas = ambil<HTMLCanvasElement>("kanvas");
  const ctx = kanvas.getContext("2d")!;
  const bingkaiStatis = ambil<HTMLImageElement>("bingkai-statis");
  const tombolKosong = ambil<HTMLButtonElement>("pilih-kosong");
  const inputBerkas = ambil<HTMLInputElement>("berkas");
  const kendali = ambil<HTMLElement>("kendali");
  const slider = ambil<HTMLInputElement>("zoom");
  const tombolUnduh = ambil<HTMLButtonElement>("unduh");
  const tombolBagikan = ambil<HTMLButtonElement>("bagikan");
  const pesan = ambil<HTMLElement>("pesan");
  const paragrafCaption = [...ambil<HTMLElement>("caption").children] as HTMLElement[];
  /** Caption yang sedang tampil. Dibaca setiap kali disalin, karena ajakannya berganti menurut tanggal (scripts/waktu.ts). */
  const isiCaption = () =>
    paragrafCaption
      .filter((p) => !p.hidden)
      .map((p) => p.textContent?.trim())
      .join("\n\n");
  const tombolSalin = ambil<HTMLButtonElement>("salin");
  const labelSalin = ambil<HTMLElement>("salin-label");

  const W = kanvas.width;
  const H = kanvas.height;
  const namaFile = `${akar.dataset.namaFile || "twibbon"}.jpg`;

  let bingkai: HTMLImageElement | null = null;
  let lubang: Kotak = { x: 0, y: 0, w: W, h: H };
  let foto: Sumber | null = null;
  /** Skala yang pas menutup lubang (zoom 1). */
  let skalaDasar = 1;
  let zoom = 1;
  /** Posisi pojok kiri atas foto di kanvas. */
  let px = 0;
  let py = 0;
  /** Hasil JPG terakhir, dibuat lebih dulu supaya tombol Bagikan bisa langsung memanggil share. */
  let hasil: File | null = null;
  let jadwalHasil = 0;

  // ---------- Bingkai ----------

  /** Alasan Unduh dan Bagikan belum bisa dipakai selama `bingkai` masih null. */
  let pesanBingkai = "Bingkai masih dimuat. Coba lagi sebentar.";
  const img = new Image();
  img.src = akar.dataset.bingkai!;
  img
    .decode()
    .then(() => {
      bingkai = img;
      lubang = cariLubang(img);
      // Foto yang dipilih sebelum bingkai siap dipasang ulang sesuai lubang bingkai.
      if (foto) aturUlang();
      else gambar();
      bingkaiStatis.hidden = true;
      if (pesan.textContent === pesanBingkai) tampilkanPesan("Bingkai siap. Silakan coba lagi.");
    })
    .catch(() => {
      pesanBingkai = "Bingkai gagal dimuat. Muat ulang halaman.";
      tampilkanPesan(pesanBingkai);
    });

  /** Kotak terkecil yang memuat semua piksel bingkai yang transparan. */
  function cariLubang(sumber: HTMLImageElement): Kotak {
    const c = document.createElement("canvas");
    c.width = W;
    c.height = H;
    const x2d = c.getContext("2d", { willReadFrequently: true })!;
    x2d.drawImage(sumber, 0, 0, W, H);
    const data = x2d.getImageData(0, 0, W, H).data;
    let kiri = W,
      atas = H,
      kanan = -1,
      bawah = -1;
    for (let y = 0; y < H; y++) {
      for (let x = 0; x < W; x++) {
        if (data[(y * W + x) * 4 + 3] < 128) {
          if (x < kiri) kiri = x;
          if (x > kanan) kanan = x;
          if (y < atas) atas = y;
          if (y > bawah) bawah = y;
        }
      }
    }
    return kanan < 0 ? { x: 0, y: 0, w: W, h: H } : { x: kiri, y: atas, w: kanan - kiri + 1, h: bawah - atas + 1 };
  }

  // ---------- Gambar ----------

  function ukuranFoto() {
    const s = skalaDasar * zoom;
    return { w: foto!.width * s, h: foto!.height * s };
  }

  /** Jaga agar foto selalu menutup seluruh lubang. */
  function batasi() {
    if (!foto) return;
    const { w, h } = ukuranFoto();
    px = Math.min(lubang.x, Math.max(lubang.x + lubang.w - w, px));
    py = Math.min(lubang.y, Math.max(lubang.y + lubang.h - h, py));
  }

  function gambar() {
    ctx.fillStyle = "#ffffff";
    ctx.fillRect(0, 0, W, H);
    if (foto) {
      const { w, h } = ukuranFoto();
      ctx.imageSmoothingQuality = "high";
      ctx.drawImage(foto, px, py, w, h);
    }
    if (bingkai) ctx.drawImage(bingkai, 0, 0, W, H);
  }

  function setelah() {
    batasi();
    gambar();
    hasil = null;
    clearTimeout(jadwalHasil);
    jadwalHasil = window.setTimeout(buatHasil, 400);
  }

  function pasangZoom(baru: number) {
    zoom = baru;
    slider.value = String(zoom);
    slider.setAttribute("aria-valuetext", `${Math.round(zoom * 100)} persen`);
  }

  function aturUlang() {
    if (!foto) return;
    skalaDasar = Math.max(lubang.w / foto.width, lubang.h / foto.height);
    pasangZoom(1);
    const { w, h } = ukuranFoto();
    px = lubang.x + (lubang.w - w) / 2;
    py = lubang.y + (lubang.h - h) / 2;
    setelah();
  }

  /** Ubah zoom dengan titik (cx, cy) di kanvas tetap di tempatnya. */
  function ubahZoom(baru: number, cx = lubang.x + lubang.w / 2, cy = lubang.y + lubang.h / 2) {
    if (!foto) return;
    baru = Math.min(ZOOM_MAKS, Math.max(1, baru));
    const rasio = baru / zoom;
    px = cx - (cx - px) * rasio;
    py = cy - (cy - py) * rasio;
    pasangZoom(baru);
    setelah();
  }

  // ---------- Memuat foto ----------

  async function muatFoto(berkas: File) {
    tampilkanPesan("Memuat foto...");
    const url = URL.createObjectURL(berkas);
    try {
      const gambarFoto = new Image();
      gambarFoto.src = url;
      await gambarFoto.decode();
      foto = perkecil(gambarFoto);
      kendali.hidden = false;
      if (!tombolKosong.hidden) {
        // Tombol Unggah hilang, jadi fokus pindah ke foto. Saat Ganti foto, fokus tetap di tombolnya.
        tombolKosong.hidden = true;
        kanvas.focus({ preventScroll: true });
      }
      tampilkanPesan("Foto siap. Geser foto atau pakai tombol panah untuk mengatur posisi. Cubit dengan dua jari atau pakai penggeser untuk memperbesar.");
      aturUlang();
    } catch {
      tampilkanPesan("Foto tidak bisa dibuka. Coba foto berformat JPG atau PNG.");
    } finally {
      URL.revokeObjectURL(url);
    }
  }

  function perkecil(sumber: HTMLImageElement): Sumber {
    const lebar = sumber.naturalWidth;
    const tinggi = sumber.naturalHeight;
    const skala = SISI_MAKS / Math.max(lebar, tinggi);
    // Salin ke kanvas juga untuk foto kecil, supaya object URL bisa langsung dilepas.
    const c = document.createElement("canvas");
    c.width = Math.round(lebar * Math.min(1, skala));
    c.height = Math.round(tinggi * Math.min(1, skala));
    const x2d = c.getContext("2d")!;
    x2d.imageSmoothingQuality = "high";
    x2d.drawImage(sumber, 0, 0, c.width, c.height);
    return c;
  }

  function pilihFoto() {
    inputBerkas.value = "";
    inputBerkas.click();
  }

  inputBerkas.addEventListener("change", () => {
    const berkas = inputBerkas.files?.[0];
    if (berkas) muatFoto(berkas);
  });
  tombolKosong.addEventListener("click", pilihFoto);
  ambil<HTMLButtonElement>("ganti").addEventListener("click", pilihFoto);
  ambil<HTMLButtonElement>("atur-ulang").addEventListener("click", aturUlang);
  ambil<HTMLButtonElement>("hapus").addEventListener("click", () => {
    foto = null;
    hasil = null;
    clearTimeout(jadwalHasil);
    kendali.hidden = true;
    tombolKosong.hidden = false;
    tombolKosong.focus();
    gambar();
    tampilkanPesan("Foto dihapus.");
  });

  // ---------- Geser, cubit, roda mouse, keyboard ----------

  const penunjuk = new Map<number, { x: number; y: number }>();

  /** Posisi penunjuk dalam koordinat kanvas. */
  function titik(e: PointerEvent | WheelEvent) {
    const r = kanvas.getBoundingClientRect();
    return { x: ((e.clientX - r.left) / r.width) * W, y: ((e.clientY - r.top) / r.height) * H };
  }

  function jarakDanTengah() {
    const [a, b] = [...penunjuk.values()];
    return { jarak: Math.hypot(a.x - b.x, a.y - b.y), x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
  }

  kanvas.addEventListener("pointerdown", (e) => {
    if (!foto) {
      pilihFoto();
      return;
    }
    kanvas.setPointerCapture(e.pointerId);
    penunjuk.set(e.pointerId, titik(e));
  });

  kanvas.addEventListener("pointermove", (e) => {
    const lama = penunjuk.get(e.pointerId);
    if (!lama || !foto) return;
    const baru = titik(e);
    if (penunjuk.size === 1) {
      px += baru.x - lama.x;
      py += baru.y - lama.y;
      penunjuk.set(e.pointerId, baru);
      setelah();
    } else if (penunjuk.size === 2) {
      const sebelum = jarakDanTengah();
      penunjuk.set(e.pointerId, baru);
      const sesudah = jarakDanTengah();
      px += sesudah.x - sebelum.x;
      py += sesudah.y - sebelum.y;
      if (sebelum.jarak > 0) ubahZoom(zoom * (sesudah.jarak / sebelum.jarak), sesudah.x, sesudah.y);
      else setelah();
    }
  });

  const lepas = (e: PointerEvent) => penunjuk.delete(e.pointerId);
  kanvas.addEventListener("pointerup", lepas);
  kanvas.addEventListener("pointercancel", lepas);

  kanvas.addEventListener(
    "wheel",
    (e) => {
      if (!foto) return;
      e.preventDefault();
      const { x, y } = titik(e);
      ubahZoom(zoom * Math.exp(-e.deltaY * 0.0015), x, y);
    },
    { passive: false },
  );

  kanvas.addEventListener("keydown", (e) => {
    if (!foto) {
      if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        pilihFoto();
      }
      return;
    }
    const langkah = e.shiftKey ? 60 : 15;
    const gerak: Record<string, [number, number]> = {
      ArrowLeft: [-langkah, 0],
      ArrowRight: [langkah, 0],
      ArrowUp: [0, -langkah],
      ArrowDown: [0, langkah],
    };
    if (gerak[e.key]) {
      e.preventDefault();
      px += gerak[e.key][0];
      py += gerak[e.key][1];
      setelah();
    } else if (e.key === "+" || e.key === "=") {
      e.preventDefault();
      ubahZoom(zoom * 1.1);
    } else if (e.key === "-") {
      e.preventDefault();
      ubahZoom(zoom / 1.1);
    }
  });

  slider.addEventListener("input", () => ubahZoom(Number(slider.value)));

  // ---------- Unduh dan bagikan ----------

  function buatHasil(): Promise<File | null> {
    clearTimeout(jadwalHasil);
    if (!foto || !bingkai) return Promise.resolve(null);
    return new Promise((selesai) => {
      kanvas.toBlob(
        (blob) => {
          hasil = blob ? new File([blob], namaFile, { type: "image/jpeg" }) : null;
          selesai(hasil);
        },
        "image/jpeg",
        KUALITAS_JPG,
      );
    });
  }

  tombolUnduh.addEventListener("click", async () => {
    if (!bingkai) return tampilkanPesan(pesanBingkai);
    // Dipanggil sebelum menunggu apa pun, karena browser hanya mengizinkan penyalinan tepat setelah ketukan.
    const tersalin = salin(isiCaption());
    const berkas = hasil ?? (await buatHasil());
    if (!berkas) return;
    const url = URL.createObjectURL(berkas);
    const a = document.createElement("a");
    a.href = url;
    a.download = namaFile;
    document.body.append(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10_000);
    // Browser tidak memberi tahu apakah unduhan berhasil, jadi pesannya juga menyebut jalan keluarnya.
    const simpan = "Twibbon disimpan ke Unduhan atau Galeri. Tidak ada? Buka halaman ini di Chrome atau Safari, lalu unduh lagi.";
    tampilkanPesan((await tersalin) ? `Caption tersalin. ${simpan}` : `${simpan} Jangan lupa salin caption-nya.`);
  });

  // Bagikan hanya tampil bila browser bisa membagikan berkas (umumnya HP).
  const bisaBagikan =
    typeof navigator.canShare === "function" &&
    navigator.canShare({ files: [new File([new Blob()], "uji.jpg", { type: "image/jpeg" })] });
  tombolBagikan.hidden = !bisaBagikan;

  tombolBagikan.addEventListener("click", async () => {
    if (!bingkai) return tampilkanPesan(pesanBingkai);
    // Instagram mengabaikan teks dari menu bagikan, jadi caption disalin dulu untuk ditempel.
    salin(isiCaption()).then((ok) => ok && tampilkanPesan("Caption tersalin. Tempel di Instagram setelah memilih foto."));
    const berkas = hasil ?? (await buatHasil());
    if (!berkas) return;
    try {
      await navigator.share({ files: [berkas] });
    } catch (e) {
      if ((e as DOMException).name !== "AbortError")
        tampilkanPesan("Tidak bisa membuka menu bagikan. Tekan Unduh, lalu unggah dari galeri.");
    }
  });

  // ---------- Caption ----------

  async function salin(teks: string): Promise<boolean> {
    try {
      await navigator.clipboard.writeText(teks);
      return true;
    } catch {
      const fokus = document.activeElement as HTMLElement | null;
      const area = document.createElement("textarea");
      area.value = teks;
      area.setAttribute("readonly", "");
      area.style.cssText = "position:fixed;opacity:0;top:0;left:0";
      document.body.append(area);
      area.select();
      let ok = false;
      try {
        ok = document.execCommand("copy");
      } catch {
        ok = false;
      }
      area.remove();
      fokus?.focus({ preventScroll: true });
      return ok;
    }
  }

  let jadwalLabel = 0;
  tombolSalin.addEventListener("click", async () => {
    const ok = await salin(isiCaption());
    labelSalin.textContent = ok ? "Tersalin" : "Gagal, salin manual";
    clearTimeout(jadwalLabel);
    jadwalLabel = window.setTimeout(() => (labelSalin.textContent = "Salin caption"), 2500);
  });

  // ---------- Pesan ----------

  function tampilkanPesan(teks: string) {
    pesan.textContent = teks;
  }
}
