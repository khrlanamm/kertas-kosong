// Pembangkit data tiruan untuk tes skor IRT. Semua acak berbenih, jadi hasil tes selalu sama.

/** Pembangkit bilangan acak mulberry32: `u` seragam 0-1, `n` normal baku. */
export function acak(benih) {
  let s = benih >>> 0;
  const u = () => {
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const n = () => Math.sqrt(-2 * Math.log(1 - u())) * Math.cos(2 * Math.PI * u());
  return { u, n };
}

/** Jawaban 0/1 dari model 2PL dengan tebakan `c`. */
export function matriks(r, { peserta, soal, sdLogA = 0.35, c = 0, theta = Array.from({ length: peserta }, r.n) }) {
  const a = Array.from({ length: soal }, () => Math.exp(sdLogA * r.n()));
  const b = Array.from({ length: soal }, r.n);
  const x = new Int8Array(peserta * soal);
  theta.forEach((t, i) => {
    for (let j = 0; j < soal; j++) x[i * soal + j] = r.u() < c + (1 - c) / (1 + Math.exp(-a[j] * (t - b[j]))) ? 1 : 0;
  });
  return { x, a, b, theta };
}

/** Pola jawaban ("1" dan "0") per peserta dari `matriks`. */
export const polaDari = (x, soal) => Array.from({ length: x.length / soal }, (_, i) => Array.from(x.slice(i * soal, (i + 1) * soal)).join(""));

export function korelasi(x, y) {
  const rata = (v) => v.reduce((s, k) => s + k, 0) / v.length;
  const mx = rata(x);
  const my = rata(y);
  let xy = 0;
  let xx = 0;
  let yy = 0;
  x.forEach((v, i) => {
    xy += (v - mx) * (y[i] - my);
    xx += (v - mx) ** 2;
    yy += (y[i] - my) ** 2;
  });
  return xy / Math.sqrt(xx * yy);
}
