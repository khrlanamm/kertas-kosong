// Templat pemuat Flutter (tokennya diisi saat `flutter build web`). Sama dengan pemuat bawaan, ditambah tanda tahap
// untuk layar muat di web/muat.js: 1 mengunduh, 2 menyiapkan mesin, 3 menjalankan aplikasi. Kegagalan dikirim sebagai
// `muat-gagal` supaya layar muat menampilkan tombol "Muat ulang".
{{flutter_js}}
{{flutter_build_config}}

(() => {
  const kirimTahap = (n) => window.dispatchEvent(new CustomEvent("muat-tahap", { detail: n }));
  const kirimGagal = (galat) => {
    console.error("Portal gagal dimuat:", galat);
    window.dispatchEvent(new CustomEvent("muat-gagal", { detail: String(galat) }));
  };

  kirimTahap(1);
  try {
    const pemuatan = _flutter.loader.load({
      serviceWorkerSettings: {
        serviceWorkerVersion: {{flutter_service_worker_version}},
      },
      onEntrypointLoaded: async (engineInitializer) => {
        try {
          kirimTahap(2);
          const appRunner = await engineInitializer.initializeEngine();
          kirimTahap(3);
          await appRunner.runApp();
        } catch (galat) {
          kirimGagal(galat);
        }
      },
    });
    Promise.resolve(pemuatan).catch(kirimGagal);
  } catch (galat) {
    kirimGagal(galat);
  }
})();
