// Rencana salinan bank soal ke satu subtes tryout (kontrak bagian 8.8). Modul MURNI: menerima keadaan yang sudah dibaca
// (dokumen bank, dokumen target yang sudah ada, urutan tertinggi) dan menghasilkan dokumen yang harus dibuat beserta butir yang
// dilewati dan alasannya. Pengendali memakainya dua kali: sekali sebelum transaksi (mengumpulkan gambar yang perlu disalin) dan
// sekali di dalam transaksi (keadaan terbaru).
import {
  GALAT_GAMBAR_SALIN,
  GAMBAR_BANK_PER_BUTIR_MAKS,
  alasanDitolak,
  klasifikasiGambar,
  ubahGambarMarkdown,
  type KonteksGambar,
} from "./gambar.js";
import {
  ALASAN,
  idSoalTarget,
  idSoalTargetSah,
  idStimulusTarget,
  petakanSoal,
  petakanStimulus,
  ubahTeksButir,
  validasiButir,
  type DokSoalTryout,
  type DokStimulusTryout,
} from "./pemeta.js";

export interface MasukanRencana {
  subtesId: string;
  /** Id butir bank menurut urutan masukan; urutan soal di tryout mengikutinya. */
  soalIds: readonly string[];
  /** Data dokumen bank (semuanya sudah dipastikan ada dan disetujui oleh pemanggil). */
  bank: ReadonlyMap<string, unknown>;
  /** Id dokumen `ujian/{id}/soal` yang sudah ada (`b-{bankId}`). Menentukan keadaan "sudah disalin". */
  soalTargetAda: ReadonlySet<string>;
  /** Id dokumen `ujian/{id}/stimulus` yang sudah ada. */
  stimulusAda: ReadonlySet<string>;
  /** Nilai `urutan` tertinggi pada subtes itu (0 bila belum ada soal). */
  urutanTertinggi: number;
  konteks: KonteksGambar;
  /** URL gambar bank sendiri -> URL gambar hasil salinan di `soal/{ujianId}/`; null bila salinannya tidak ada. */
  gambarBaru: (url: string) => string | null;
}

export interface RencanaSoal {
  bankId: string;
  soalId: string;
  dok: DokSoalTryout;
}
export interface RencanaStimulus {
  id: string;
  dok: DokStimulusTryout;
}
export interface HasilRencana {
  /** Dokumen soal yang dibuat, menurut urutan masukan; `dok.urutan` sudah dihitung. */
  soal: RencanaSoal[];
  /** Stimulus yang belum ada dan dibuat oleh butir pertama kelompoknya. */
  stimulus: RencanaStimulus[];
  /** Butir yang dilewati menurut urutan masukan. */
  dilewati: { id: string; alasan: string }[];
  /** URL gambar bank (asli) yang benar-benar dipakai dokumen yang dibuat; sisa salinan lain boleh dibuang. */
  gambarDipakai: ReadonlySet<string>;
}

/** Id stimulus yang mungkin dibutuhkan, supaya pengendali bisa membaca ada tidaknya sebelum menyusun rencana. */
export function idStimulusKandidat(m: Pick<MasukanRencana, "subtesId" | "soalIds" | "bank">): string[] {
  const hasil = new Set<string>();
  for (const bankId of m.soalIds) {
    const v = validasiButir(m.bank.get(bankId));
    if (!v.ok) continue;
    const id = idStimulusTarget(m.subtesId, bankId, v.butir);
    if (id !== null) hasil.add(id);
  }
  return [...hasil];
}

export function susunRencana(m: MasukanRencana): HasilRencana {
  const soal: RencanaSoal[] = [];
  const stimulus: RencanaStimulus[] = [];
  const dilewati: { id: string; alasan: string }[] = [];
  const gambarDipakai = new Set<string>();
  const stimulusDirencanakan = new Set<string>();
  let urutan = m.urutanTertinggi;

  for (const bankId of m.soalIds) {
    const soalId = idSoalTarget(bankId);
    const lewati = (alasan: string) => {
      dilewati.push({ id: bankId, alasan });
    };
    // Keadaan "sudah disalin" hanya ditentukan dari dokumen target, dan didahulukan: butir yang sudah disalin tidak
    // diperiksa ulang dan gambarnya tidak disalin lagi.
    if (m.soalTargetAda.has(soalId)) {
      lewati(ALASAN.sudahDisalin);
      continue;
    }
    if (!idSoalTargetSah(bankId)) {
      lewati(ALASAN.idPanjang);
      continue;
    }
    const v = validasiButir(m.bank.get(bankId));
    if (!v.ok) {
      lewati(v.alasan);
      continue;
    }

    // Gambar: bank sendiri disalin (lewat `gambarBaru`), situs sendiri dibiarkan, selebihnya ditolak.
    const dipakaiButir = new Set<string>();
    let alasanGambar: string | null = null;
    const ubahUrl = (url: string): string | null => {
      const k = klasifikasiGambar(url, m.konteks);
      if (k.jenis === "situs") return url;
      if (k.jenis === "ditolak") {
        alasanGambar ??= alasanDitolak(k.alasan);
        return null;
      }
      if (!dipakaiButir.has(url) && dipakaiButir.size >= GAMBAR_BANK_PER_BUTIR_MAKS) {
        alasanGambar ??= GALAT_GAMBAR_SALIN;
        return null;
      }
      const baru = m.gambarBaru(url);
      if (baru === null) {
        alasanGambar ??= GALAT_GAMBAR_SALIN;
        return null;
      }
      dipakaiButir.add(url);
      return baru;
    };
    const ubahTeks = (teks: string) => ubahGambarMarkdown(teks, ubahUrl);

    const butir = ubahTeksButir(v.butir, ubahTeks);
    if (butir === null) {
      lewati(alasanGambar ?? GALAT_GAMBAR_SALIN);
      continue;
    }

    // Stimulus: dibuat oleh butir pertama kelompoknya bila belum ada; butir berikutnya hanya menunjuknya.
    const stimulusId = idStimulusTarget(m.subtesId, bankId, v.butir);
    let dokStimulus: DokStimulusTryout | null = null;
    if (stimulusId !== null && v.butir.bacaan !== null && !m.stimulusAda.has(stimulusId) && !stimulusDirencanakan.has(stimulusId)) {
      const judul = ubahTeks(v.butir.bacaan.judul);
      const teks = ubahTeks(v.butir.bacaan.teks);
      if (judul === null || teks === null) {
        lewati(alasanGambar ?? GALAT_GAMBAR_SALIN);
        continue;
      }
      dokStimulus = petakanStimulus(m.subtesId, { judul, teks });
    }

    urutan += 1;
    soal.push({ bankId, soalId, dok: petakanSoal(butir, { subtesId: m.subtesId, urutan, stimulusId }) });
    if (stimulusId !== null && dokStimulus !== null) {
      stimulus.push({ id: stimulusId, dok: dokStimulus });
      stimulusDirencanakan.add(stimulusId);
    }
    for (const url of dipakaiButir) gambarDipakai.add(url);
  }

  return { soal, stimulus, dilewati, gambarDipakai };
}
