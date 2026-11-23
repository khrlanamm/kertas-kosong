/// Versi portal yang sedang berjalan. Diisi saat build lewat `--dart-define=VERSI_PORTAL=...`
/// (atau berkas env), dan bernilai `dev` bila tidak diisi. Ditampilkan di halaman Profil supaya
/// laporan masalah bisa menyebut versi yang dipakai.
const String versiPortal = String.fromEnvironment('VERSI_PORTAL', defaultValue: 'dev');
