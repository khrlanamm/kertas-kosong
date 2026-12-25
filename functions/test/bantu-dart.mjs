// Pembaca kode Dart secukupnya untuk tes, tanpa memasang Dart. Dipakai unit/periksa-kompilasi.test.mjs untuk mencari pola
// yang salah dikompilasi dart2js; cacatnya dijelaskan di apps/portal/tool/periksa-kompilasi.mjs.

const KURUNG = new Map([["(", ")"], ["[", "]"], ["{", "}"]]);
const PENUTUP = [...KURUNG.values()];
const KOSONG = /\s+|\/\/[^\n]*|\/\*[^]*?\*\//y;
const KUTIP = /(r?)('''|"""|'|")/y;
const KATA = /[A-Za-z_$][\w$]*/y;
const KATA_INTERPOLASI = /[A-Za-z_]\w*/y;
const TANDA = /\d[\w.]*|=>|==|!=|<=|>=|\?\?=|~\/=|<<=|>>=|[-+*/%&|^]=|\+\+|--|&&|\|\||\?\?|\?\.\.|\.\.\.|\.\.|\?\.|[^]/y;

/**
 * Potongan kode [dart]: `[{ teks, letak, induk, pasangan }]`, tanpa komentar dan isi teks. Interpolasi tetap ikut: `'$nama'`
 * menghasilkan kata `nama`, dan `'${…}'` menghasilkan `{`, isinya, lalu `}`. [induk] = nomor kurung buka yang memuatnya, atau
 * -1; [pasangan] = nomor kurung lawannya.
 */
export function uraikanDart(dart) {
  const potongan = [], terbuka = [];
  let i = 0;
  const ambil = (pola) => {
    pola.lastIndex = i;
    const m = pola.exec(dart);
    if (m) i = pola.lastIndex;
    return m;
  };
  const catat = ({ 0: teks, index: letak }) => {
    const x = { teks, letak };
    if (PENUTUP.includes(teks)) {
      x.pasangan = terbuka.pop();
      if (KURUNG.get(potongan[x.pasangan]?.teks) !== teks) throw new Error(`Kurung "${teks}" di huruf ke-${letak} tidak punya pasangan.`);
      potongan[x.pasangan].pasangan = potongan.length;
    }
    x.induk = terbuka.at(-1) ?? -1;
    if (KURUNG.has(teks)) terbuka.push(potongan.length);
    potongan.push(x);
  };
  function isiTeks([, mentah, kutip]) {
    while (!dart.startsWith(kutip, i)) {
      if (i >= dart.length) throw new Error("Ada teks yang tidak ditutup.");
      const c = dart[i++];
      if (mentah) continue;
      if (c === "\\") i++;
      if (c === "$" && dart[i] === "{") kode(terbuka.length);
      else if (c === "$") catat(ambil(KATA_INTERPOLASI));
    }
    i += kutip.length;
  }
  /** Uraikan sampai habis, atau sampai kurung `${…}` yang dibuka pada kedalaman [batas] tertutup lagi. */
  function kode(batas) {
    while (i < dart.length) {
      if (ambil(KOSONG)) continue;
      const teks = ambil(KUTIP);
      if (teks) isiTeks(teks);
      else catat(ambil(KATA) ?? ambil(TANDA));
      if (!teks && terbuka.length === batas) return;
    }
  }
  kode();
  if (terbuka.length > 0) throw new Error(`Kurung di huruf ke-${potongan[terbuka[0]].letak} tidak ditutup.`);
  return potongan;
}

const salahSatu = (x, ...teks) => teks.includes(x?.teks);

/** Nomor potongan terakhir ekspresi yang dimulai di [i]. Koma di dalam `<String, int>` belum mengakhirinya. */
function akhirEkspresi(p, i) {
  for (let tipe = 0; i < p.length; i++) {
    if (p[i].teks === "<" && /^([A-Z]\w*|int|double|bool|num|dynamic|void)$/.test(p[i + 1]?.teks)) tipe++;
    else if (p[i].teks === ">" && tipe > 0) tipe--;
    else if (KURUNG.has(p[i].teks)) i = p[i].pasangan;
    else if (salahSatu(p[i], ";", ")", "]", "}") || (p[i].teks === "," && tipe === 0)) return i - 1;
  }
  return i - 1;
}

/** Nomor `{` atau `=>` bila `(…)` yang dibuka di [i] diikuti badan fungsi atau blok, selain itu undefined. */
function badanSesudah(p, i) {
  let j = p[i].pasangan + 1;
  while (salahSatu(p[j], "async", "sync", "*")) j++;
  return salahSatu(p[j], "{", "=>") ? j : undefined;
}

/** Badan semua fungsi, getter, dan closure, dari yang terluar: `[{ awal, akhir }]`; [awal] = nomor `{` atau `=>`-nya. */
function badanFungsi(p) {
  // `A(:final x) => y` di dalam `switch (…) { … }` adalah lengan switch, bukan closure.
  const lenganSwitch = (i) => {
    const b = p[i].induk;
    if (p[b - 1]?.teks !== ")" || p[p[b - 1].pasangan - 1].teks !== "switch" || salahSatu(p[b + 1], "case", "default")) return false;
    for (let j = i - 1; j > b; j--) if (p[j].induk === b && salahSatu(p[j], ",", "=>")) return p[j].teks === ",";
    return true;
  };
  const awal = p.flatMap((x, i) => {
    if (x.teks === "get" && salahSatu(p[i + 2], "{", "=>", "async")) return [p[i + 2].teks === "async" ? i + 3 : i + 2];
    if (x.teks !== "(" || salahSatu(p[i - 1], "if", "for", "while", "switch", "catch")) return [];
    const badan = badanSesudah(p, i);
    return badan === undefined || (p[badan].teks === "=>" && lenganSwitch(badan)) ? [] : [badan];
  });
  return awal.map((i) => ({ awal: i, akhir: p[i].pasangan ?? akhirEkspresi(p, i + 1) }));
}

/** Semua `try`: `[{ awal, badan, tangkapan, akhir }]`; [badan] dan [tangkapan] (on, catch, finally) = nomor `{`-nya. */
function daftarTry(p) {
  return p.flatMap((x, awal) => {
    if (x.teks !== "try" || p[awal + 1]?.teks !== "{") return [];
    const tangkapan = [];
    let akhir = p[awal + 1].pasangan;
    while (salahSatu(p[akhir + 1], "on", "catch", "finally")) {
      let i = akhir + 1;
      while (p[i].teks !== "{") i = (p[i].pasangan ?? i) + 1;
      tangkapan.push(i);
      akhir = p[i].pasangan;
    }
    return [{ awal, badan: awal + 1, tangkapan, akhir }];
  });
}

const BUKAN_TIPE = /^(return|await|throw|in|is|as|new|yield|case|when|else|do|assert)$/;

/**
 * Nama di [i] didahului tipe, `var`, `final`, atau `late`: `final x`, `String x`, `String? x`, `List<int> x` (tandanya menempel,
 * beda dari `a > x` dan `a ? x = 1 : 2`).
 */
function bertipe(p, i) {
  const sebelum = p[i - 1]?.teks ?? "";
  if (!/^[A-Za-z_$]/.test(p[i].teks)) return false;
  if ([">", "?"].includes(sebelum)) return p[i - 2] !== undefined && p[i - 2].letak + p[i - 2].teks.length === p[i - 1].letak;
  return /^\w+$/.test(sebelum) && !BUKAN_TIPE.test(sebelum);
}

/** Nama sesudah koma di [i] dideklarasikan pernyataan yang sama dengan nama sebelumnya: `var a = 0, b = 0;` dan `Object? a, b;`. */
function deklarasiLanjutan(p, i) {
  const blok = p[i].induk;
  if (p[i - 1]?.teks !== "," || p[blok]?.teks !== "{") return false;
  for (let j = i - 2; j > blok; j--) {
    // `}` yang langsung diikuti kata menutup pernyataan sebelumnya, bukan bagian nilai awal seperti `{'a': 1}, b`.
    if (p[j].teks === ";" || (p[j].teks === "}" && /^\w/.test(p[j + 1].teks))) return false;
    if (salahSatu(p[j + 1], "=", ",") && bertipe(p, j)) return true;
    if (PENUTUP.includes(p[j].teks)) j = p[j].pasangan;
  }
  return false;
}

/** Bila nama di [i] sebuah deklarasi: `{ awal, akhir }`; [akhir] = potongan terakhir yang masih melihatnya. */
function deklarasiDi(p, i) {
  if (!salahSatu(p[i + 1], "=", ";", ",", ")", "}", "]", "in")) return undefined;
  let b = p[i].induk;
  // Parameter tanpa tipe: `(a, x) => …` dan `catch (e, x) {`.
  const parameter = () => salahSatu(p[i - 1], "(", ",") && p[b]?.teks === "(" && !salahSatu(p[b - 1], "if", "while", "switch") && badanSesudah(p, b);
  if (!bertipe(p, i) && !parameter() && !deklarasiLanjutan(p, i)) return undefined;
  // Parameter dan kepala `for` terlihat sampai ujung badan sesudahnya; `{int? x}` dan `[int? x]` bagian dari `(…)`-nya.
  while (b > 0 && (p[b].teks === "[" || (p[b].teks === "{" && salahSatu(p[b - 1], "(", ",")))) b = p[b].induk;
  if (p[b]?.teks !== "(") return { awal: i, akhir: p[b]?.pasangan ?? p.length - 1 };
  const badan = badanSesudah(p, b);
  return { awal: i, akhir: p[badan]?.pasangan ?? akhirEkspresi(p, (badan ?? p[b].pasangan) + 1) };
}

/**
 * Variabel lokal yang dipakai closure, diisi di catch atau finally (atau hanya kadang-kadang di badan `try`), lalu dibaca
 * langsung sesudah `try` itu: `[{ nama, letak }]`, dengan [letak] = letak pengisiannya. Kolom objek tidak diperiksa.
 */
export function cariPolaDart(dart) {
  const p = uraikanDart(dart), fungsi = badanFungsi(p), temuan = new Map();
  const fungsiDi = (i) => fungsi.findLast((f) => f.awal <= i && i <= f.akhir);
  const milikObjek = (i) => salahSatu(p[i - 1], ".", "..", "?.", "?..");
  const mengisi = (i) => /^(([-+*/%&|^]|\?\?|~\/|<<|>>)?=|\+\+|--)$/.test(p[i + 1]?.teks) || salahSatu(p[i - 1], "++", "--");
  const membaca = (i) => p[i + 1]?.teks !== "=" && !(p[i + 1]?.teks === ":" && salahSatu(p[i - 1], "(", ",") && p[p[i].induk].teks === "(");

  // Nomor potongan tiap nama, dan deklarasinya.
  const kata = Map.groupBy([...p.keys()].filter((i) => /^[A-Za-z_$]/.test(p[i].teks) && !milikObjek(i)), (i) => p[i].teks);
  const deklarasi = new Map();
  const pemilik = (i) => {
    const nama = p[i].teks;
    if (!deklarasi.has(nama)) deklarasi.set(nama, kata.get(nama).map((j) => deklarasiDi(p, j)).filter(Boolean));
    return deklarasi.get(nama).findLast((d) => d.awal <= i && i <= d.akhir);
  };

  for (const t of daftarTry(p)) {
    const fungsiTry = fungsiDi(t.awal);
    for (let i = t.awal; i < t.akhir; i++) {
      if (!mengisi(i) || !kata.get(p[i].teks)?.includes(i) || fungsiDi(i) !== fungsiTry) continue;
      const milik = pemilik(i);
      if (!milik || milik.awal > t.awal || fungsiDi(milik.akhir) !== fungsiTry) continue;
      // Pengisian yang selalu terjadi di badan `try` tidak bermasalah: hanya satu jalan yang masih membawa nilai lama.
      if (p[i].induk === t.badan && salahSatu(p[i - 1], "{", ";", "}")) continue;
      const rujukan = kata.get(p[i].teks).filter((j) => j !== milik.awal && pemilik(j) === milik);
      const diClosure = rujukan.some((j) => fungsiDi(j) !== fungsiTry);
      const dibacaSesudah = rujukan.some((j) => j > t.akhir && fungsiDi(j) === fungsiTry && membaca(j));
      if (diClosure && dibacaSesudah) temuan.set(i, { nama: p[i].teks, letak: p[i].letak });
    }
  }
  return [...temuan.values()];
}
