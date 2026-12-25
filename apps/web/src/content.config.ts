import { defineCollection } from "astro:content";
import { glob } from "astro/loaders";
import { z } from "astro/zod";

/**
 * Kegiatan: seminar, tryout, bimbel, dan acara lain.
 * Satu file Markdown di `src/content/kegiatan/` = satu halaman `/kegiatan/<nama-file>`.
 */
const kegiatan = defineCollection({
  loader: glob({ base: "./src/content/kegiatan", pattern: "**/*.md" }),
  schema: ({ image }) =>
    z.object({
      judul: z.string(),
      jenis: z.enum(["seminar", "tryout", "bimbel", "berbagi", "lainnya"]),
      /** Tanggal mulai, format YYYY-MM-DD. */
      tanggal: z.coerce.date(),
      /** Tanggal selesai untuk kegiatan lebih dari sehari (opsional). */
      tanggalSelesai: z.coerce.date().optional(),
      /** Jam pelaksanaan (opsional), contoh: "09.00-11.30 WIB". */
      waktu: z.string().optional(),
      /** Contoh: "Daring (Zoom)" atau nama tempat. */
      lokasi: z.string(),
      /** Tautan Google Maps ke lokasi (opsional). */
      peta: z.url().optional(),
      /** Satu-dua kalimat untuk kartu, dan untuk pratinjau link bila `deskripsi` kosong. */
      ringkasan: z.string(),
      /** Deskripsi untuk Google dan pratinjau link (opsional). Taruh info terpenting di depan, paling panjang 155 huruf. */
      deskripsi: z.string().optional(),
      /** Judul lengkap untuk tab browser dan Google (opsional), mis. bila judul biasa terlalu panjang. */
      judulSeo: z.string().optional(),
      /** Poster atau foto: path relatif dari file Markdown ini. */
      poster: image().optional(),
      /** Teks alternatif foto. Tanpa ini dipakai judul kegiatan. */
      posterAlt: z.string().optional(),
      /** Keterangan kecil di bawah foto, mis. bila fotonya dari tahun lain. */
      posterKet: z.string().optional(),
      /** true bila poster penuh tulisan, supaya kartu menampilkannya utuh dan tidak dipotong. */
      posterUtuh: z.boolean().default(false),
      /** Foto lain, tampil di bawah isi. Pilih foto ramai-ramai. */
      foto: z.array(z.object({ src: image(), alt: z.string() })).default([]),
      /** Peran di data/pendaftaran.ts. Tombol daftarnya mengikuti tanggal buka dan tutup peran itu. */
      daftarSebagai: z.enum(["seminar", "peserta"]).optional(),
      /** Tautan pendaftaran lain, untuk kegiatan yang tidak ada di data/pendaftaran.ts. Hilang otomatis setelah kegiatan selesai. */
      pendaftaran: z.url().optional(),
      /** true = hanya tampil saat `npm run dev`, tidak ikut dipublikasikan. */
      draft: z.boolean().default(false),
    }),
});

export const collections = { kegiatan };
