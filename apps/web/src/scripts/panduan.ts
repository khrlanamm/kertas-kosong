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

/** Batas kepadatan piksel supaya HP tidak kehabisan memori. */
const DPR_MAKS = 2;

interface Halaman {
  nomor: number;
  bingkai: HTMLDivElement;
  kanvas: HTMLCanvasElement;
  lebarTergambar: number;
  sedangGambar: boolean;
}

interface AnotasiTautan {
  subtype: string;
  rect: number[];
  url?: string;
  dest?: string | unknown[] | null;
}

const akar = document.querySelector<HTMLElement>("[data-penampil]");
if (akar) jalankan(akar).catch((e) => gagal(akar, e));

function gagal(akar: HTMLElement, e: unknown) {
  console.error(e);
  const url = akar.dataset.pdf!;
  akar.innerHTML = "";
  const p = document.createElement("p");
  p.className = "rounded-2xl bg-white p-6 text-center text-slate-600";
  p.append("Buku tidak bisa ditampilkan di browser ini. ");
  const a = document.createElement("a");
  a.href = url;
  a.className = "font-semibold text-tinta-700 underline";
  a.textContent = "Buka PDF-nya langsung";
  p.append(a, ".");
  akar.append(p);
}

async function jalankan(akar: HTMLElement) {
  const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
  pdfjs.GlobalWorkerOptions.workerSrc = workerUrl;
  const pdf: PDFDocumentProxy = await pdfjs.getDocument({ url: akar.dataset.pdf! }).promise;

  const penanda = document.querySelector<HTMLElement>("[data-penanda]");
  akar.querySelector("[data-status]")?.remove();

  // Ukuran semua halaman diambil dulu supaya tinggi bingkai benar sebelum digambar (tidak melompat saat menggulir).
  const halaman: Halaman[] = [];
  for (let n = 1; n <= pdf.numPages; n++) {
    const page = await pdf.getPage(n);
    const vp = page.getViewport({ scale: 1 });
    const bingkai = document.createElement("div");
    bingkai.id = `hal-${n}`;
    bingkai.className = "relative scroll-mt-28 overflow-hidden rounded-md bg-white shadow-sm ring-1 ring-tinta-100";
    bingkai.style.aspectRatio = `${vp.width} / ${vp.height}`;
    bingkai.dataset.nomor = String(n);
    bingkai.setAttribute("role", "img");
    bingkai.setAttribute("aria-label", `Halaman ${n} dari ${pdf.numPages}`);
    const kanvas = kanvasKosong();
    bingkai.append(kanvas);
    akar.append(bingkai);
    halaman.push({ nomor: n, bingkai, kanvas, lebarTergambar: 0, sedangGambar: false });
    pasangTautan(pdf, page, vp, bingkai);
  }
  if (penanda) penanda.textContent = `${pdf.numPages} halaman`;

  const gambar = async (h: Halaman) => {
    const lebar = h.bingkai.clientWidth;
    if (h.sedangGambar || lebar === 0 || Math.abs(lebar - h.lebarTergambar) < 2) return;
    h.sedangGambar = true;
    try {
      const page = await pdf.getPage(h.nomor);
      const dpr = Math.min(window.devicePixelRatio || 1, DPR_MAKS);
      const vp = page.getViewport({ scale: (lebar / page.getViewport({ scale: 1 }).width) * dpr });
      // Gambar ke kanvas baru lalu tukar, supaya halaman tidak berkedip putih saat digambar ulang.
      const baru = document.createElement("canvas");
      baru.className = h.kanvas.className;
      baru.width = Math.floor(vp.width);
      baru.height = Math.floor(vp.height);
      await page.render({ canvas: baru, canvasContext: baru.getContext("2d")!, viewport: vp }).promise;
      h.kanvas.replaceWith(baru);
      lepas(h.kanvas);
      h.kanvas = baru;
      h.lebarTergambar = lebar;
    } finally {
      h.sedangGambar = false;
    }
  };

  const dekat = new IntersectionObserver(
    (entri) => {
      for (const e of entri) {
        if (!e.isIntersecting) continue;
        const h = halaman[Number((e.target as HTMLElement).dataset.nomor) - 1];
        gambar(h).catch(console.error);
      }
    },
    { rootMargin: "150% 0px" },
  );
  halaman.forEach((h) => dekat.observe(h.bingkai));

  // Safari iOS membatasi total memori kanvas per tab. Kanvas halaman yang sudah jauh dari layar dilepas,
  // lalu digambar lagi oleh pengamat di atas saat halaman itu didekati kembali.
  const jauh = new IntersectionObserver(
    (entri) => {
      for (const e of entri) {
        if (e.isIntersecting) continue;
        const h = halaman[Number((e.target as HTMLElement).dataset.nomor) - 1];
        if (!h.lebarTergambar || h.sedangGambar) continue;
        const kosong = kanvasKosong();
        h.kanvas.replaceWith(kosong);
        lepas(h.kanvas);
        h.kanvas = kosong;
        h.lebarTergambar = 0;
      }
    },
    { rootMargin: "400% 0px" },
  );
  halaman.forEach((h) => jauh.observe(h.bingkai));

  // Penanda halaman: halaman yang paling banyak terlihat.
  const terlihat = new Map<number, number>();
  const pengamatPenanda = new IntersectionObserver(
    (entri) => {
      for (const e of entri) terlihat.set(Number((e.target as HTMLElement).dataset.nomor), e.intersectionRatio);
      let terbaik = 1;
      let rasio = -1;
      terlihat.forEach((r, n) => {
        if (r > rasio) [terbaik, rasio] = [n, r];
      });
      if (penanda && rasio > 0) penanda.textContent = `Halaman ${terbaik} dari ${pdf.numPages}`;
    },
    { threshold: [0, 0.25, 0.5, 0.75, 1] },
  );
  halaman.forEach((h) => pengamatPenanda.observe(h.bingkai));

  // Gambar ulang halaman yang sudah tergambar bila lebar layar berubah (misalnya HP diputar).
  let tunda = 0;
  window.addEventListener("resize", () => {
    clearTimeout(tunda);
    tunda = window.setTimeout(() => {
      for (const h of halaman) {
        const r = h.bingkai.getBoundingClientRect();
        if (h.lebarTergambar && r.bottom > -innerHeight && r.top < innerHeight * 2) gambar(h).catch(console.error);
        else if (h.lebarTergambar) h.lebarTergambar = -1;
      }
    }, 200);
  });
}

/** Kanvas penampung tanpa piksel (bawaan browser 300 x 150) untuk halaman yang belum atau tidak lagi digambar. */
function kanvasKosong() {
  const kanvas = document.createElement("canvas");
  kanvas.className = "absolute inset-0 h-full w-full";
  lepas(kanvas);
  return kanvas;
}

/** Kosongkan kanvas yang tidak dipakai lagi: Safari baru melepas memorinya bila ukurannya dinolkan. */
function lepas(kanvas: HTMLCanvasElement) {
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
