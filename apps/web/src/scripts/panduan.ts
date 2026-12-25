/**
 * Penampil PDF di halaman /panduan-relawan.
 *
 * Mengapa tidak <iframe>: Safari di iPhone hanya menampilkan halaman pertama PDF di iframe,
 * dan Chrome di Android langsung mengunduhnya. Di sini tiap halaman digambar ke <canvas> selebar layar
 * dengan pdf.js (build legacy supaya jalan di browser HP lama), hanya saat halaman itu mendekati layar.
 * Tautan di PDF (daftar isi, WhatsApp, alamat web) dipasang sebagai <a> di atas kanvas.
 */
import type { PDFDocumentProxy, PDFPageProxy, PageViewport } from "pdfjs-dist";
import workerUrl from "pdfjs-dist/legacy/build/pdf.worker.min.mjs?url";

/** Batas kepadatan dan jumlah piksel per halaman supaya HP tidak kehabisan memori, juga saat halaman diperbesar. */
const DPR_MAKS = 2;
const PIKSEL_MAKS = 8_000_000;

/** Halaman digambar sejak berjarak 1,5 tinggi layar, dan dilepas lagi setelah berjarak 4 tinggi layar. */
const JARAK_GAMBAR = 1.5;
const JARAK_LEPAS = 4;

interface Halaman {
  nomor: number;
  bingkai: HTMLElement;
  /** Kosong selama halaman belum digambar atau sudah dilepas. */
  kanvas?: HTMLCanvasElement;
  lebarTergambar: number;
  sedangGambar: boolean;
  jauh: boolean;
}

interface AnotasiTautan {
  subtype: string;
  rect: number[];
  url?: string;
  dest?: string | unknown[] | null;
}

const akar = document.querySelector<HTMLElement>("[data-penampil]");
if (akar) {
  siapkanBilah(akar);
  jalankan(akar).catch((e) => gagal(akar, e));
}

function gagal(akar: HTMLElement, e: unknown) {
  console.error(e);
  document.querySelectorAll<HTMLElement>("[data-alat]").forEach((el) => (el.hidden = true));
  const p = document.createElement("p");
  p.className = "rounded-2xl bg-white p-6 text-center text-slate-600";
  p.append("Buku tidak bisa ditampilkan di browser ini. ");
  const a = document.createElement("a");
  a.href = akar.dataset.pdf!;
  a.className = "font-semibold text-tinta-700 underline";
  a.textContent = "Buka PDF-nya langsung";
  p.append(a, ".");
  akar.replaceChildren(p);
}

const semuaBingkai = (akar: HTMLElement) => [...akar.querySelectorAll<HTMLElement>("[data-nomor]")];

/** Menu "Daftar isi" dan tombol "Perbesar". Keduanya sudah berfungsi sebelum PDF selesai diunduh. */
function siapkanBilah(akar: HTMLElement) {
  const isi = document.querySelector<HTMLDetailsElement>("[data-isi]");
  isi?.addEventListener("click", (e) => {
    if ((e.target as Element).closest("a")) isi.open = false;
  });
  isi?.addEventListener("focusout", (e) => {
    if (e.relatedTarget && !isi.contains(e.relatedTarget as Node)) isi.open = false;
  });
  document.addEventListener("pointerdown", (e) => {
    if (isi?.open && !isi.contains(e.target as Node)) isi.open = false;
  });
  document.addEventListener("keydown", (e) => {
    if (e.key !== "Escape" || !isi?.open) return;
    isi.open = false;
    isi.querySelector("summary")?.focus();
  });

  const wadah = akar.closest<HTMLElement>("[data-wadah]");
  const tombol = document.querySelector<HTMLButtonElement>("[data-perbesar]");
  tombol?.addEventListener("click", () => {
    if (!wadah) return;
    // Titik baca di tepi bawah bilah dipertahankan, karena tinggi semua halaman berubah.
    const garis = tombol.getBoundingClientRect().bottom;
    const kini = semuaBingkai(akar).find((b) => b.getBoundingClientRect().bottom > garis);
    const lama = kini?.getBoundingClientRect();
    const besar = wadah.classList.toggle("besar");
    tombol.querySelector("[data-perbesar-teks]")!.textContent = besar ? "Kecilkan" : "Perbesar";
    tombol.querySelector<HTMLElement>("[data-ikon-besar]")!.hidden = besar;
    tombol.querySelector<HTMLElement>("[data-ikon-kecil]")!.hidden = !besar;
    // Wadah yang bisa digeser harus bisa dijangkau keyboard: Tab, lalu panah kiri dan kanan.
    if (besar) {
      wadah.tabIndex = 0;
      wadah.setAttribute("role", "region");
      wadah.setAttribute("aria-label", "Halaman buku yang diperbesar, bisa digeser ke samping");
    } else for (const a of ["tabindex", "role", "aria-label"]) wadah.removeAttribute(a);
    if (kini && lama) {
      const baru = kini.getBoundingClientRect();
      const terbaca = Math.max(0, garis - lama.top) / lama.height;
      scrollBy({ top: baru.top - lama.top + terbaca * (baru.height - lama.height), behavior: "instant" });
    }
    dispatchEvent(new Event("resize"));
  });
}

async function jalankan(akar: HTMLElement) {
  const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
  pdfjs.GlobalWorkerOptions.workerSrc = workerUrl;
  const muat = pdfjs.getDocument({ url: akar.dataset.pdf! });
  const status = akar.querySelector<HTMLElement>("[data-status]");
  // Jumlah total dari server tidak dipakai, karena berisi ukuran terkompresi.
  muat.onProgress = ({ loaded }: { loaded: number }) => {
    if (status) status.textContent = `Memuat buku... ${(loaded / 1e6).toLocaleString("id-ID", { minimumFractionDigits: 1, maximumFractionDigits: 1 })} dari ${akar.dataset.ukuran}`;
  };
  const pdf: PDFDocumentProxy = await muat.promise;
  if (status) status.textContent = "Menyiapkan halaman...";

  // Jumlah bingkai di HTML berasal dari data/panduan.ts. Bila PDF baru lebih panjang atau lebih pendek, bingkainya disesuaikan.
  const bingkai = semuaBingkai(akar);
  bingkai.splice(pdf.numPages).forEach((b) => b.remove());
  for (let n = bingkai.length + 1; n <= pdf.numPages; n++) {
    const b = bingkai[n - 2].cloneNode(true) as HTMLElement;
    b.id = `hal-${n}`;
    b.dataset.nomor = String(n);
    b.querySelector("p")!.textContent = `Halaman ${n}`;
    akar.append(b);
    bingkai.push(b);
  }
  const jumlah = document.querySelector<HTMLElement>("[data-jumlah]");
  if (jumlah) jumlah.textContent = String(pdf.numPages);
  const halaman: Halaman[] = bingkai.map((b, i) => {
    b.setAttribute("aria-label", `Halaman ${i + 1} dari ${pdf.numPages}`);
    return { nomor: i + 1, bingkai: b, lebarTergambar: 0, sedangGambar: false, jauh: false };
  });
  const dari = (e: IntersectionObserverEntry) => halaman[Number((e.target as HTMLElement).dataset.nomor) - 1];

  const gambar = async (h: Halaman): Promise<void> => {
    const lebar = h.bingkai.clientWidth;
    if (h.sedangGambar || h.jauh || lebar === 0 || Math.abs(lebar - h.lebarTergambar) < 2) return;
    h.sedangGambar = true;
    try {
      const page = await pdf.getPage(h.nomor);
      const asli = page.getViewport({ scale: 1 });
      const skala = lebar / asli.width;
      const dpr = Math.min(window.devicePixelRatio || 1, DPR_MAKS, Math.sqrt(PIKSEL_MAKS / (lebar * asli.height * skala)));
      const vp = page.getViewport({ scale: skala * dpr });
      // Gambar ke kanvas baru lalu tukar, supaya halaman tidak berkedip putih saat digambar ulang.
      const baru = document.createElement("canvas");
      baru.className = "absolute inset-0 h-full w-full";
      baru.setAttribute("aria-hidden", "true");
      baru.width = Math.floor(vp.width);
      baru.height = Math.floor(vp.height);
      await page.render({ canvas: baru, canvasContext: baru.getContext("2d")!, viewport: vp }).promise;
      const lama = h.kanvas;
      if (lama) {
        lama.replaceWith(baru);
        kosongkan(lama);
      } else {
        // Kanvas menutup teks penampung, tetapi tetap di bawah tautan. Sampul HTML tidak diperlukan lagi.
        h.bingkai.querySelector("[data-sampul]")?.remove();
        const penampung = h.bingkai.querySelector(":scope > p");
        if (penampung) penampung.after(baru);
        else h.bingkai.prepend(baru);
      }
      h.kanvas = baru;
      h.lebarTergambar = lebar;
    } finally {
      h.sedangGambar = false;
    }
    // Selama digambar, halaman ini bisa sudah menjauh, atau lebarnya berubah.
    if (h.jauh) lepas(h);
    else if (Math.abs(h.bingkai.clientWidth - lebar) >= 2) await gambar(h);
  };

  // Safari iOS membatasi total memori kanvas per tab. Kanvas halaman yang sudah jauh dari layar dilepas,
  // lalu digambar lagi saat halaman itu didekati kembali.
  const lepas = (h: Halaman) => {
    if (!h.kanvas || h.sedangGambar) return;
    h.kanvas.remove();
    kosongkan(h.kanvas);
    h.kanvas = undefined;
    h.lebarTergambar = 0;
    pdf.getPage(h.nomor).then((p) => p.cleanup()).catch(console.error);
  };

  const jauh = new IntersectionObserver(
    (entri) => {
      for (const e of entri) {
        const h = dari(e);
        h.jauh = !e.isIntersecting;
        if (h.jauh) lepas(h);
      }
    },
    { rootMargin: `${JARAK_LEPAS * 100}% 0px` },
  );
  halaman.forEach((h) => jauh.observe(h.bingkai));

  const dekat = new IntersectionObserver(
    (entri) => {
      for (const e of entri) {
        if (!e.isIntersecting) continue;
        const h = dari(e);
        h.jauh = false;
        gambar(h).catch(console.error);
      }
    },
    { rootMargin: `${JARAK_GAMBAR * 100}% 0px` },
  );
  halaman.forEach((h) => dekat.observe(h.bingkai));

  // Penanda halaman: halaman yang paling banyak terlihat.
  const penanda = document.querySelector<HTMLElement>("[data-penanda]");
  const terlihat = new Map<number, number>();
  const pengamatPenanda = new IntersectionObserver(
    (entri) => {
      for (const e of entri) terlihat.set(dari(e).nomor, e.intersectionRatio);
      let terbaik = 1;
      let rasio = -1;
      terlihat.forEach((r, n) => {
        if (r > rasio) [terbaik, rasio] = [n, r];
      });
      if (penanda && rasio > 0) penanda.textContent = String(terbaik);
    },
    { threshold: Array.from({ length: 21 }, (_, i) => i / 20) },
  );
  halaman.forEach((h) => pengamatPenanda.observe(h.bingkai));

  // Gambar ulang halaman di dekat layar bila lebarnya berubah, misalnya HP diputar atau halaman diperbesar.
  // Halaman lain digambar ulang oleh pengamat `dekat` saat didekati.
  let tunda = 0;
  window.addEventListener("resize", () => {
    clearTimeout(tunda);
    tunda = window.setTimeout(() => {
      for (const h of halaman) {
        const r = h.bingkai.getBoundingClientRect();
        if (r.bottom > -innerHeight * JARAK_GAMBAR && r.top < innerHeight * (1 + JARAK_GAMBAR)) gambar(h).catch(console.error);
      }
    }, 200);
  });

  for (const h of halaman) {
    const page = await pdf.getPage(h.nomor);
    const vp = page.getViewport({ scale: 1 });
    h.bingkai.style.aspectRatio = `${vp.width} / ${vp.height}`;
    pasangTautan(pdf, page, vp, h.bingkai).catch(console.error);
  }
}

/** Kosongkan kanvas yang tidak dipakai lagi: Safari baru melepas memorinya bila ukurannya dinolkan. */
function kosongkan(kanvas: HTMLCanvasElement) {
  kanvas.width = 0;
  kanvas.height = 0;
}

/** Pasang tautan PDF sebagai <a> berposisi persen di atas kanvas. */
async function pasangTautan(pdf: PDFDocumentProxy, page: PDFPageProxy, vp: PageViewport, bingkai: HTMLElement) {
  const anotasi = (await page.getAnnotations({ intent: "display" })) as AnotasiTautan[];
  for (const a of anotasi) {
    if (a.subtype !== "Link") continue;
    const [x1, y1, x2, y2] = vp.convertToViewportRectangle(a.rect);
    const el = document.createElement("a");
    el.className = "absolute block rounded-sm hover:bg-tinta-500/10 focus-visible:outline-2 focus-visible:outline-tinta-600";
    el.style.left = `${(Math.min(x1, x2) / vp.width) * 100}%`;
    el.style.top = `${(Math.min(y1, y2) / vp.height) * 100}%`;
    el.style.width = `${(Math.abs(x2 - x1) / vp.width) * 100}%`;
    el.style.height = `${(Math.abs(y2 - y1) / vp.height) * 100}%`;
    if (a.url) {
      if (!/^(https:|mailto:)/i.test(a.url)) continue;
      el.href = a.url;
      if (a.url.startsWith("https:")) {
        el.target = "_blank";
        el.rel = "noopener";
      }
      el.setAttribute("aria-label", a.url.replace(/^(https:\/\/|mailto:)/, ""));
    } else if (a.dest) {
      const tujuan = typeof a.dest === "string" ? await pdf.getDestination(a.dest) : a.dest;
      const ref = tujuan?.[0];
      if (!ref || typeof ref !== "object") continue;
      const nomor = (await pdf.getPageIndex(ref as Parameters<PDFDocumentProxy["getPageIndex"]>[0])) + 1;
      el.href = `#hal-${nomor}`;
      el.setAttribute("aria-label", `Ke halaman ${nomor}`);
    } else continue;
    bingkai.append(el);
  }
}
