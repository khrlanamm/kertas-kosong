// Layar muat bertahap: tampil sejak HTML terbuka sampai portal benar-benar siap dipakai. Berkas terpisah supaya CSP bisa
// ditegakkan tanpa mengizinkan skrip inline.
//
// Tahap dikirim lewat CustomEvent `muat-tahap` (detail 1..4):
//   1 Mengunduh portal     flutter_bootstrap.js mulai mengunduh main.dart.js
//   2 Menyiapkan tampilan  main.dart.js termuat, mesin Flutter (CanvasKit) disiapkan
//   3 Membuka portal       aplikasi Dart dijalankan
//   4 Memeriksa akunmu     frame pertama Flutter tergambar (`flutter-first-frame`); akun, profil, dan konteks dibaca
// Flutter mengirim `portal-siap` saat halaman tujuan pertama tampil (lib/util/siap.dart): bilah melompat ke 100%, lalu
// layar memudar dan dihapus. `muat-gagal`, galat skrip portal, atau unduhan yang ditolak sebelum frame pertama menampilkan pesan
// gagal dan tombol "Muat ulang". Waktu saja tidak pernah berarti gagal: tahap yang lama tidak berganti hanya memberi tombolnya.
(() => {
  const layar = document.getElementById("layar-muat");
  if (!layar) return;

  const ambil = (id) => document.getElementById(id);
  const jalur = ambil("muat-jalur");
  const isi = ambil("muat-isi");
  const label = ambil("muat-label");
  const langkah = ambil("muat-langkah");
  const lambat = ambil("muat-lambat");
  const buntu = ambil("muat-buntu");
  const teksBuntu = ambil("muat-buntu-teks");
  const kemajuan = ambil("muat-kemajuan");
  const gagal = ambil("muat-gagal");
  const tombolUlang = ambil("muat-ulang");
  const tombolUlangBuntu = ambil("muat-ulang-buntu");

  // Alamat /v dibuka dari QR di sertifikat atau surat, sering oleh orang di luar K3: layar muatnya menyebut verifikasi, bukan
  // nama portal, dan tidak menyebut akun karena halaman itu tidak memerlukannya.
  const verifikasi = /^\/v(\/|$)/.test(location.pathname);
  if (verifikasi) layar.querySelector(".muat-nama").textContent = "Verifikasi dokumen";

  // Rentang persen tiap tahap. Di dalam tahap, bilah merayap mendekati batas atasnya: setiap `paruh` milidetik sisa jaraknya
  // tinggal separuh, jadi bilah terus bergerak tanpa pernah mencapai batas sebelum tahap berikutnya datang.
  const TAHAP = {
    1: { label: verifikasi ? "Membuka halaman verifikasi" : "Mengunduh portal", dari: 0, sampai: 60, paruh: 4000 },
    2: { label: "Menyiapkan tampilan", dari: 60, sampai: 82, paruh: 1500 },
    3: { label: "Membuka portal", dari: 82, sampai: 92, paruh: 1000 },
    4: { label: verifikasi ? "Memeriksa dokumen" : "Memeriksa akunmu", dari: 92, sampai: 99, paruh: 1500 },
  };
  const JUMLAH_TAHAP = 4;
  const DETAK_MS = 200;
  const LAMBAT_MS = 12000;
  // Tombol "Muat ulang" ditawarkan bila satu tahap tidak berganti selama ini; pemuatannya tetap berjalan. Tahap 1 paling lama:
  // main.dart.js dan canvaskit.wasm diunduh bersamaan, dan memuat ulang di tengahnya mengulang dari nol.
  const BUNTU_MS = { 1: 90000, 2: 40000, 3: 40000 };
  // Jika `portal-siap` tidak pernah datang, layar tetap dihapus sekian lama setelah frame pertama.
  const CADANGAN_MS = 15000;
  const kurangiGerak = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;

  let tahap = 0;
  let persen = 0;
  let tuntas = false;
  let galat = false;
  let pewaktuBuntu = 0;

  const gambar = () => {
    // Bilah penuh digeser, bukan diskalakan, supaya ujung bulatnya tidak gepeng.
    isi.style.transform = `translateX(${persen - 100}%)`;
    jalur.setAttribute("aria-valuenow", String(Math.round(persen)));
  };

  const aturTahap = (n) => {
    const data = TAHAP[n];
    // Tahap hanya maju; tahap yang terlambat datang diabaikan.
    if (tuntas || galat || !data || n <= tahap) return;
    tahap = n;
    persen = Math.max(persen, data.dari);
    if (label.textContent !== data.label) label.textContent = data.label;
    langkah.textContent = `Langkah ${n} dari ${JUMLAH_TAHAP}`;
    gambar();
    buntu.hidden = true;
    clearTimeout(pewaktuBuntu);
    if (BUNTU_MS[n]) pewaktuBuntu = setTimeout(tawarkanMuatUlang, BUNTU_MS[n]);
  };

  function tawarkanMuatUlang() {
    const awal = tahap === 1 ? "Unduhan pertama bisa lebih dari satu menit di jaringan lambat. " : "";
    teksBuntu.textContent = `${awal}Kalau tetap berhenti di sini, tekan Muat ulang.`;
    buntu.hidden = false;
  }

  const merayap = () => {
    const data = TAHAP[tahap];
    if (!data) return;
    persen += (data.sampai - persen) * (1 - Math.pow(0.5, DETAK_MS / data.paruh));
    gambar();
  };

  const detak = setInterval(merayap, DETAK_MS);
  const pesanLambat = setTimeout(() => {
    if (!tuntas && !galat) lambat.hidden = false;
  }, LAMBAT_MS);
  let cadangan = 0;

  // Galat sebelum frame pertama dari skrip portal sendiri (flutter_bootstrap.js, main.dart.js) berarti portal tidak akan
  // tampil. Galat skrip pihak ketiga (SDK, ekstensi browser) dan gambar diabaikan: portal tetap bisa jalan, dan kegagalan
  // yang memang fatal dikirim sendiri sebagai `muat-gagal` (flutter_bootstrap.js, lib/main.dart). Galat muat skrip tidak
  // menggelembung, jadi didengar pada fase capture.
  const dariPortal = (alamat) => {
    try {
      return Boolean(alamat) && new URL(alamat, location.href).origin === location.origin;
    } catch {
      return false;
    }
  };
  const saatGalat = (e) => {
    if (e instanceof ErrorEvent) {
      if (dariPortal(e.filename)) tampilkanGagal();
      return;
    }
    const sasaran = e.target;
    if (sasaran instanceof HTMLScriptElement && dariPortal(sasaran.src)) tampilkanGagal();
  };
  // Pemuat skrip Firebase dan CanvasKit membuang penolakan unduhannya: `await` yang menunggunya tidak pernah selesai, dan hanya
  // `unhandledrejection` yang memberi tahu. Penolakan dari luar portal (ekstensi browser) bisa salah terbaca; layarnya tetap
  // tertutup sendiri begitu `portal-siap` datang.
  const GALAT_UNDUH = new Set(["TypeError", "CompileError", "LinkError", "AbortError", "NetworkError"]);
  const saatDitolak = (e) => {
    if (GALAT_UNDUH.has(e.reason?.name)) tampilkanGagal();
  };
  const lepasPendengarGalat = () => {
    window.removeEventListener("error", saatGalat, true);
    window.removeEventListener("unhandledrejection", saatDitolak);
  };

  const saatTahap = (e) => aturTahap(Number(e.detail));
  const saatGagal = () => tampilkanGagal();
  const saatFramePertama = () => {
    lepasPendengarGalat();
    aturTahap(4);
    cadangan = setTimeout(tuntaskan, CADANGAN_MS);
  };

  const lepasSemua = () => {
    clearInterval(detak);
    clearTimeout(pesanLambat);
    clearTimeout(pewaktuBuntu);
    clearTimeout(cadangan);
    lepasPendengarGalat();
    window.removeEventListener("muat-tahap", saatTahap);
    window.removeEventListener("muat-gagal", saatGagal);
    window.removeEventListener("portal-siap", tuntaskan);
    window.removeEventListener("flutter-first-frame", saatFramePertama);
    tombolUlang.removeEventListener("click", muatUlang);
    tombolUlangBuntu.removeEventListener("click", muatUlang);
  };

  // Portal siap: bilah penuh sebentar, layar memudar, lalu dihapus. Setelah ini tidak ada yang bisa memunculkannya lagi.
  function tuntaskan() {
    if (tuntas) return;
    tuntas = true;
    lepasSemua();
    layar.classList.add("tuntas");
    if (kurangiGerak) {
      layar.remove();
      return;
    }
    if (!galat) {
      persen = 100;
      isi.style.transitionDuration = "150ms";
      gambar();
    }
    setTimeout(() => {
      layar.classList.add("pudar");
      setTimeout(() => layar.remove(), 220);
    }, galat ? 0 : 180);
  }

  function tampilkanGagal() {
    if (tuntas || galat) return;
    galat = true;
    clearInterval(detak);
    clearTimeout(pesanLambat);
    clearTimeout(pewaktuBuntu);
    kemajuan.hidden = true;
    gagal.hidden = false;
    tombolUlang.focus({ preventScroll: true });
  }

  function muatUlang() {
    location.reload();
  }

  window.addEventListener("error", saatGalat, true);
  window.addEventListener("unhandledrejection", saatDitolak);
  window.addEventListener("muat-tahap", saatTahap);
  window.addEventListener("muat-gagal", saatGagal);
  window.addEventListener("portal-siap", tuntaskan);
  window.addEventListener("flutter-first-frame", saatFramePertama, { once: true });
  tombolUlang.addEventListener("click", muatUlang);
  tombolUlangBuntu.addEventListener("click", muatUlang);

  aturTahap(1);
})();
