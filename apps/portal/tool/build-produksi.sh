#!/bin/sh
# Build portal produksi untuk situs Hosting kertas-kosong-portal; dipanggil predeploy di firebase.json.
# Perintahnya ada di berkas ini karena Firebase CLI melewati perintah predeploy yang memuat '=' tanpa galat:
# deploy 3 Desember 2026 mengunggah build emulator lama yang tertinggal di build/web.
set -eu
cd "$(dirname "$0")/.."

if [ ! -f env/produksi.json ]; then
  echo "env/produksi.json tidak ada; buat dari env/produksi.contoh.json." >&2
  exit 1
fi
if grep -Eq '"PAKAI_EMULATOR"[[:space:]]*:[[:space:]]*"?true' env/produksi.json; then
  echo "env/produksi.json menyalakan PAKAI_EMULATOR; batal." >&2
  exit 1
fi

versi="$(date +%Y-%m-%d-%H%M)-$(git rev-parse --short HEAD)"
# Hapus build lama dulu: bila build gagal, deploy ikut gagal alih-alih mengunggah isi lama. Yang berhenti di tengah jalan juga dihapus.
rm -rf build/web
trap 'rm -rf build/web' EXIT
flutter build web --release --dart-define-from-file=env/produksi.json --dart-define=VERSI_PORTAL="$versi"
test -f build/web/main.dart.js
# Tab yang masih terbuka membandingkan versinya dengan berkas ini (lib/widget/penjaga_versi.dart).
printf '{"versi":"%s"}\n' "$versi" > build/web/versi.json
test -s build/web/versi.json
# Tes portal berjalan di Dart VM, jadi cacat dart2js hanya terlihat di hasil kompilasi (lihat berkasnya). Butuh paket
# typescript dari functions/node_modules.
node tool/periksa-kompilasi.mjs build/web/main.dart.js build/web/main.dart.js_*.part.js
# Font rumus dan bagian main.dart.js yang dimuat belakangan, termasuk bagian untuk tab dari rilis sebelumnya (lihat berkasnya).
node tool/ramping.mjs build/web https://portal.kertaskosong.id
trap - EXIT
echo "Portal produksi siap, VERSI_PORTAL=$versi"
