/**
 * Item Response Theory (IRT) untuk satu subtes: Rasch dan dua parameter (2PL). Modul murni, tanpa Firebase.
 *
 * Peluang peserta berkemampuan θ menjawab benar soal j: P = 1 / (1 + exp(-a_j (θ - b_j))), dengan b tingkat kesulitan dan
 * a daya beda. Parameter soal diestimasi dengan marginal maximum likelihood lewat algoritma EM (Bock & Aitkin 1981), ditambah
 * prior normal pada log a dan b supaya stabil untuk peserta yang sedikit. Kemampuan peserta diestimasi dengan EAP, yang tetap
 * terhingga untuk peserta yang benar semua atau salah semua.
 *
 * Diuji terhadap data publik LSAT6 dan pemulihan parameter di `test/unit/irt.test.mjs`.
 */

/** Isi matriks jawaban: benar, salah (termasuk kosong), atau soal tidak disajikan ke peserta itu. */
export const BENAR = 1;
export const SALAH = 0;
export const TIDAK_DISAJIKAN = -1;

export interface OpsiKalibrasi {
  /** `rasch`: satu daya beda untuk semua soal. `2pl`: daya beda per soal. */
  model: "rasch" | "2pl";
  /** Rata-rata dan simpangan baku prior normal pada log a. */
  rataLogA?: number;
  sdLogA?: number;
  /** Simpangan baku prior normal pada b (rata-rata 0). */
  sdB?: number;
  /** Berhenti bila perubahan parameter terbesar di bawah ini. */
  toleransi?: number;
  maksIterasi?: number;
}

export interface HasilKalibrasi {
  a: number[];
  b: number[];
  /** Kemampuan (EAP) dan galat bakunya per peserta. */
  theta: number[];
  galat: number[];
  iterasi: number;
  konvergen: boolean;
  logLik: number;
}

const TITIK = 41;
const THETA = Array.from({ length: TITIK }, (_, q) => -4 + (8 * q) / (TITIK - 1));
const LOG_BOBOT = (() => {
  const w = THETA.map((t) => Math.exp((-t * t) / 2));
  const total = w.reduce((s, x) => s + x, 0);
  return w.map((x) => Math.log(x / total));
})();

const sigmoid = (z: number) => 1 / (1 + Math.exp(-z));
const jepit = (x: number, batas: number) => Math.max(-batas, Math.min(batas, x));

/**
 * @param x matriks jawaban n x m, baris = peserta, berisi `BENAR`, `SALAH`, atau `TIDAK_DISAJIKAN`
 */
export function kalibrasi(x: Int8Array, n: number, m: number, opsi: OpsiKalibrasi): HasilKalibrasi {
  const { model, rataLogA = 0, sdLogA = 0.5, sdB = 2, toleransi = 1e-3, maksIterasi = 1000 } = opsi;
  if (x.length !== n * m) throw new RangeError("Ukuran matriks jawaban tidak cocok.");
  const presisiA = 1 / (sdLogA * sdLogA);
  const presisiB = 1 / (sdB * sdB);

  const logA = new Float64Array(m).fill(rataLogA);
  const b = new Float64Array(m);
  for (let j = 0; j < m; j++) {
    let benar = 0;
    let disajikan = 0;
    for (let i = 0; i < n; i++) {
      const v = x[i * m + j];
      if (v === TIDAK_DISAJIKAN) continue;
      disajikan++;
      if (v === BENAR) benar++;
    }
    const p = (benar + 0.5) / (disajikan + 1);
    b[j] = -Math.log(p / (1 - p)) / Math.exp(rataLogA);
  }

  // Jumlah harapan per titik kuadratur: peserta yang disajikan soal j, dan yang menjawabnya benar.
  const cacah = new Float64Array(m * TITIK);
  const cacahBenar = new Float64Array(m * TITIK);
  const logP = new Float64Array(m * TITIK);
  const logS = new Float64Array(m * TITIK);
  const post = new Float64Array(TITIK);

  const langkahE = (simpan?: { theta: number[]; galat: number[] }): number => {
    cacah.fill(0);
    cacahBenar.fill(0);
    for (let j = 0; j < m; j++) {
      const a = Math.exp(logA[j]);
      for (let q = 0; q < TITIK; q++) {
        const z = a * (THETA[q] - b[j]);
        logP[j * TITIK + q] = -Math.log1p(Math.exp(-z));
        logS[j * TITIK + q] = -Math.log1p(Math.exp(z));
      }
    }
    let logLik = 0;
    for (let i = 0; i < n; i++) {
      for (let q = 0; q < TITIK; q++) post[q] = LOG_BOBOT[q];
      for (let j = 0; j < m; j++) {
        const v = x[i * m + j];
        if (v === TIDAK_DISAJIKAN) continue;
        const tabel = v === BENAR ? logP : logS;
        for (let q = 0; q < TITIK; q++) post[q] += tabel[j * TITIK + q];
      }
      let maks = -Infinity;
      for (let q = 0; q < TITIK; q++) if (post[q] > maks) maks = post[q];
      let total = 0;
      for (let q = 0; q < TITIK; q++) {
        post[q] = Math.exp(post[q] - maks);
        total += post[q];
      }
      logLik += maks + Math.log(total);
      let rata = 0;
      let kuadrat = 0;
      for (let q = 0; q < TITIK; q++) {
        post[q] /= total;
        rata += post[q] * THETA[q];
        kuadrat += post[q] * THETA[q] * THETA[q];
      }
      if (simpan) {
        simpan.theta[i] = rata;
        simpan.galat[i] = Math.sqrt(Math.max(0, kuadrat - rata * rata));
        continue;
      }
      for (let j = 0; j < m; j++) {
        const v = x[i * m + j];
        if (v === TIDAK_DISAJIKAN) continue;
        for (let q = 0; q < TITIK; q++) {
          cacah[j * TITIK + q] += post[q];
          if (v === BENAR) cacahBenar[j * TITIK + q] += post[q];
        }
      }
    }
    return logLik;
  };

  /** Newton-Raphson dua peubah (log a, b) untuk satu soal. */
  const langkahM2pl = (j: number): number => {
    let A = logA[j];
    let B = b[j];
    for (let k = 0; k < 4; k++) {
      const a = Math.exp(A);
      let g1 = -(A - rataLogA) * presisiA;
      let g2 = -B * presisiB;
      let h11 = presisiA;
      let h22 = presisiB;
      let h12 = 0;
      for (let q = 0; q < TITIK; q++) {
        const z = a * (THETA[q] - B);
        const p = sigmoid(z);
        const sisa = cacahBenar[j * TITIK + q] - cacah[j * TITIK + q] * p;
        const w = cacah[j * TITIK + q] * p * (1 - p);
        g1 += sisa * z;
        g2 -= sisa * a;
        h11 += w * z * z;
        h22 += w * a * a;
        h12 -= w * z * a;
      }
      const det = h11 * h22 - h12 * h12;
      const s1 = jepit((h22 * g1 - h12 * g2) / det, 0.5);
      const s2 = jepit((h11 * g2 - h12 * g1) / det, 0.7);
      A += s1;
      B += s2;
      if (Math.abs(s1) + Math.abs(s2) < 1e-6) break;
    }
    const ubah = Math.max(Math.abs(A - logA[j]), Math.abs(B - b[j]));
    logA[j] = A;
    b[j] = B;
    return ubah;
  };

  /** Daya beda bersama = Rasch dengan simpangan baku kemampuan yang ikut diestimasi. */
  const langkahMRasch = (): number => {
    let ubah = 0;
    const awal = logA[0];
    let A = awal;
    for (let k = 0; k < 3; k++) {
      const a = Math.exp(A);
      let gA = -(A - rataLogA) * presisiA;
      let hA = presisiA;
      for (let j = 0; j < m; j++) {
        let g = -b[j] * presisiB;
        let h = presisiB;
        for (let q = 0; q < TITIK; q++) {
          const p = sigmoid(a * (THETA[q] - b[j]));
          g -= (cacahBenar[j * TITIK + q] - cacah[j * TITIK + q] * p) * a;
          h += cacah[j * TITIK + q] * p * (1 - p) * a * a;
        }
        const s = jepit(g / h, 0.7);
        b[j] += s;
        ubah = Math.max(ubah, Math.abs(s));
        for (let q = 0; q < TITIK; q++) {
          const z = a * (THETA[q] - b[j]);
          const p = sigmoid(z);
          gA += (cacahBenar[j * TITIK + q] - cacah[j * TITIK + q] * p) * z;
          hA += cacah[j * TITIK + q] * p * (1 - p) * z * z;
        }
      }
      A += jepit(gA / hA, 0.3);
    }
    logA.fill(A);
    return Math.max(ubah, Math.abs(A - awal));
  };

  let iterasi = 0;
  let konvergen = false;
  while (iterasi < maksIterasi && !konvergen) {
    iterasi++;
    langkahE();
    let ubah = 0;
    if (model === "2pl") for (let j = 0; j < m; j++) ubah = Math.max(ubah, langkahM2pl(j));
    else ubah = langkahMRasch();
    if (!Number.isFinite(ubah)) break;
    konvergen = ubah < toleransi;
  }

  const theta = new Array<number>(n).fill(0);
  const galat = new Array<number>(n).fill(0);
  const logLik = langkahE({ theta, galat });
  const terhingga = Number.isFinite(logLik) && theta.every(Number.isFinite);
  return { a: Array.from(logA, Math.exp), b: Array.from(b), theta, galat, iterasi, konvergen: konvergen && terhingga, logLik };
}
