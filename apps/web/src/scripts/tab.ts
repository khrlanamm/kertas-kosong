/**
 * Tab yang bisa dipakai ulang. Tandai dengan role="tablist", isi dengan button role="tab"
 * yang punya aria-controls, dan panel role="tabpanel". Panel aktif memakai class "aktif".
 * Tanpa JavaScript semua panel tampil berurutan.
 * Tab dengan data-hash menulis pilihannya di alamat, jadi muat ulang dan tautan yang disalin membuka panel yang sama.
 */

/** Hash yang rusak, misalnya "#100%", dianggap tidak ada supaya tab tetap berfungsi. */
function idDariHash() {
  try {
    return decodeURIComponent(location.hash.slice(1).split(/[?&]/)[0]);
  } catch {
    return "";
  }
}

document.querySelectorAll<HTMLElement>('[role="tablist"]').forEach((daftar) => {
  const tab = [...daftar.querySelectorAll<HTMLButtonElement>('[role="tab"]')];

  const pilih = (terpilih: HTMLButtonElement, fokus = false) => {
    tab.forEach((t) => {
      const aktif = t === terpilih;
      t.setAttribute("aria-selected", String(aktif));
      t.tabIndex = aktif ? 0 : -1;
      document.getElementById(t.getAttribute("aria-controls") ?? "")?.classList.toggle("aktif", aktif);
    });
    if (fokus) terpilih.focus();
    daftar.dispatchEvent(new CustomEvent("ganti-tab", { detail: terpilih, bubbles: true }));
  };

  /**
   * Tautan seperti /ayo-terlibat#donasi membuka panel yang berisi #donasi.
   * Alamat pendek /donasi menaruh parameter pelacak dari Instagram atau Facebook di belakang tanda pagar
   * (#donasi?fbclid=...), jadi bagian itu dibuang dulu.
   */
  const dariTautan = () => {
    const el = document.getElementById(idDariHash());
    const panel = el?.closest('[role="tabpanel"]');
    const terkait = tab.find((t) => t.getAttribute("aria-controls") === panel?.id);
    if (el && terkait) {
      pilih(terkait);
      requestAnimationFrame(() => el.scrollIntoView());
    }
  };
  dariTautan();
  addEventListener("hashchange", dariTautan);

  // Hanya untuk pilihan pengunjung. Di `pilih`, tautan #fasilitator akan berubah menjadi #tentor.
  const catat = ({ dataset }: HTMLButtonElement) => {
    if (dataset.hash) history.replaceState(history.state, "", `#${dataset.hash}`);
  };

  tab.forEach((t, i) => {
    t.addEventListener("click", () => {
      pilih(t);
      catat(t);
    });
    t.addEventListener("keydown", (e) => {
      const tujuan: Record<string, number> = {
        ArrowRight: i + 1,
        ArrowDown: i + 1,
        ArrowLeft: i - 1,
        ArrowUp: i - 1,
        Home: 0,
        End: tab.length - 1,
      };
      if (!(e.key in tujuan)) return;
      e.preventDefault();
      const baru = tab[(tujuan[e.key] + tab.length) % tab.length];
      pilih(baru, true);
      catat(baru);
    });
  });
});
