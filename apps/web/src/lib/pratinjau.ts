import { getImage } from "astro:assets";
import { foto } from "./foto";

const LEBAR = 1200;
const TINGGI = 630;

/**
 * Gambar pratinjau link (og:image) dari foto di src/assets/foto, dipotong 1200x630.
 * Pilih foto ramai-ramai yang mendatar. Pakai: `<BaseLayout {...await pratinjauFoto("bimbel/...jpg", "Teks alternatif")} />`.
 */
export async function pratinjauFoto(path: string, alt: string) {
  const { src } = await getImage({ src: foto(path), width: LEBAR, height: TINGGI, fit: "cover", format: "jpeg" });
  return { image: src, imageWidth: LEBAR, imageHeight: TINGGI, imageAlt: alt };
}
