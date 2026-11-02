// Layar muat: tampil sampai Flutter menggambar frame pertama. Berkas terpisah supaya CSP bisa
// ditegakkan tanpa mengizinkan skrip inline.
(() => {
  const lambat = setTimeout(() => {
    const pesan = document.getElementById("muat-lambat");
    if (pesan) pesan.hidden = false;
  }, 12000);

  window.addEventListener(
    "flutter-first-frame",
    () => {
      clearTimeout(lambat);
      document.getElementById("layar-muat")?.remove();
    },
    { once: true },
  );
})();
