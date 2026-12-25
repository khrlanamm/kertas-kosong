// Alur data fungsi JavaScript keluaran dart2js, dipakai periksa-kompilasi.mjs. Tiap fungsi dipecah menjadi blok, yaitu
// deretan instruksi tanpa percabangan, lalu semua jalannya ditelusuri, termasuk jalan ke catch dan finally.
//
// Sesudah dikompilasi, fungsi `async` menjadi mesin keadaan:
//
//   var s=0,p=2,o=[],n=[]                    s: case tujuan; p: case catch yang aktif; o: tumpukan galat
//   function(a,b){if(a===1){o.push(b);s=p}   dipanggil lagi tiap await selesai; a===1 berarti await-nya melempar galat
//   for(;;)switch(s){case 0:…}               `s=7;return A.k(…)` menunggu lalu lanjut di case 7; `s=6;break` melompat
//
// `finally` menitipkan tujuan berikutnya di tumpukan n: `n.push(6);s=5;break`, dan case 5 berakhir dengan `s=n.pop()`.
//
// Instruksi di dalam blok (`simpul` = simpul pohon sintaksnya):
//   isi      register diisi: { reg, isian }                       baca     register dibaca: { reg, simpul }
//   simpan   kolom objek diisi, `i.a=v`: { simpul, sasaran, nilai } muat     kolom objek dibaca: { simpul }
//   panggil  apa pun yang lain yang bisa melempar galat            tahu     cabang `if` memastikan register sama dengan, atau
//                                                                          bukan, sebuah konstanta: { reg, konstanta, bukan }
//   tujuan, penangan, titip, ambil, titipan: perubahan s, p, dan n; hanya mengatur jalan
import { createRequire } from "node:module";

/** Paket typescript milik functions atau website, untuk mengurai JavaScript. null bila belum dipasang. */
function muatTypescript() {
  for (const paket of ["functions/package.json", "apps/web/package.json"]) {
    try {
      return createRequire(new URL(`../../../${paket}`, import.meta.url))("typescript");
    } catch (e) {
      if (e.code !== "MODULE_NOT_FOUND") throw e;
    }
  }
  return null;
}
export const ts = muatTypescript();
const K = ts?.SyntaxKind;

export function uraikan(js) {
  if (!ts) throw new Error("Pengurai JavaScript (paket typescript) tidak ditemukan.");
  const setelan = { languageVersion: ts.ScriptTarget.Latest, jsDocParsingMode: ts.JSDocParsingMode.ParseNone };
  const sumber = ts.createSourceFile("main.dart.js", js, setelan, false, ts.ScriptKind.JS);
  const galat = sumber.parseDiagnostics[0];
  if (galat) throw new Error(`Bukan JavaScript yang sah di huruf ke-${galat.start}: ${ts.flattenDiagnosticMessageText(galat.messageText, " ")}`);
  return sumber;
}

// ---------------------------------------------------------------------------------------------- simpul pohon sintaks

/** `ts.forEachChild` berhenti di tengah bila fungsinya mengembalikan sesuatu; yang ini selalu mengunjungi semua anak. */
const tiapAnak = (n, kerja) => ts.forEachChild(n, (anak) => void kerja(anak));
const tanpaKurung = (n) => {
  while (n?.kind === K.ParenthesizedExpression) n = n.expression;
  return n;
};
const pengisian = (n) =>
  n.kind === K.BinaryExpression && n.operatorToken.kind >= K.FirstAssignment && n.operatorToken.kind <= K.LastAssignment;

/** Teks konstanta ("null", "true", "0", "\"gagal\""), atau null bila bukan konstanta. `!0` dan `!1` adalah true dan false. */
export function konstanta(n) {
  n = tanpaKurung(n);
  switch (n?.kind) {
    case K.NullKeyword:
      return "null";
    case K.TrueKeyword:
      return "true";
    case K.FalseKeyword:
      return "false";
    case K.NumericLiteral:
      return n.text;
    case K.StringLiteral:
    case K.NoSubstitutionTemplateLiteral:
      return JSON.stringify(n.text);
    case K.PrefixUnaryExpression: {
      const k = konstanta(n.operand);
      if (n.operator === K.ExclamationToken && (k === "0" || k === "1")) return k === "0" ? "true" : "false";
      return n.operator === K.MinusToken && k !== null ? `-${k}` : null;
    }
    default:
      return null;
  }
}

/** Nilai yang akhirnya didapat: `v` untuk `a=b.c=v` dan untuk `x,v`. */
export function nilaiAkhir(n) {
  n = tanpaKurung(n);
  while (n.kind === K.BinaryExpression && (n.operatorToken.kind === K.EqualsToken || n.operatorToken.kind === K.CommaToken)) n = tanpaKurung(n.right);
  return n;
}

/** Nama register bila [n] berbunyi `x`, selain itu undefined. */
export const namaRegister = (n) => (n?.kind === K.Identifier ? n.text : undefined);
/** Nama register bila [n] berbunyi `!x`, selain itu undefined. */
export const registerDisangkal = (n) => {
  n = tanpaKurung(n);
  return n?.kind === K.PrefixUnaryExpression && n.operator === K.ExclamationToken ? namaRegister(tanpaKurung(n.operand)) : undefined;
};
/** Objek x bila [n] berbunyi `x.metode(…)`, selain itu undefined. */
const pemilikPanggilan = (n, metode) =>
  n?.kind === K.CallExpression && n.expression.kind === K.PropertyAccessExpression && n.expression.name.text === metode
    ? namaRegister(n.expression.expression)
    : undefined;

/** Kunjungi isi fungsi tanpa masuk ke fungsi di dalamnya; yang di dalam diserahkan ke [fungsiDalam]. */
export function telusur(fn, kerja, fungsiDalam = () => {}) {
  const jalan = (n) => {
    if (ts.isFunctionLike(n)) return fungsiDalam(n);
    kerja(n);
    tiapAnak(n, jalan);
  };
  tiapAnak(fn.body, jalan);
  if (fn.body.kind !== K.Block) kerja(fn.body);
}

// ---------------------------------------------------------------------------------------------- mengenali fungsi

/** Mesin keadaan di badan [fn]: `{ sakelar, label, tujuan, penangan, galat, titipan }` (nama s, p, o, n), atau null. */
function cariMesin(fn) {
  const param = new Set(fn.parameters.map((p) => p.name.text));
  let kepala = false, galat, penangan, mesin = null;
  telusur(fn, (n) => {
    if (mesin) {
      if (pengisian(n) && namaRegister(n.left) === mesin.tujuan) mesin.titipan ??= pemilikPanggilan(tanpaKurung(n.right), "pop");
      return;
    }
    // Kepala mesin menguji parameter pertamanya: `if(a===1)`, atau `switch(a)` untuk async*.
    const uji = n.kind === K.SwitchStatement ? n.expression : n.kind === K.BinaryExpression && konstanta(n.right) === "1" ? n.left : null;
    if (param.has(namaRegister(tanpaKurung(uji)))) kepala = true;
    galat ??= pemilikPanggilan(n, "push");
    if (galat && pengisian(n) && namaRegister(n.right)) penangan = { tujuan: namaRegister(n.left), nama: n.right.text };
    if (!kepala || n.kind !== K.ForStatement || n.initializer || n.condition || n.incrementor) return;
    let isi = n.statement, label;
    while (isi.kind === K.LabeledStatement || (isi.kind === K.Block && isi.statements.length === 1)) {
      label = isi.label?.text ?? label;
      isi = isi.statement ?? isi.statements[0];
    }
    const tujuan = isi.kind === K.SwitchStatement ? namaRegister(tanpaKurung(isi.expression)) : undefined;
    if (tujuan) mesin = { sakelar: isi, label, tujuan, galat, penangan: penangan?.tujuan === tujuan ? penangan.nama : undefined };
  });
  return mesin;
}

/**
 * Fungsi yang punya mesin async atau `try`: `{ fn, luar, mesin, jumlahTry, lingkup }`. [lingkup] berisi nama variabel dan fungsi
 * yang terlihat di situ, dari yang terluar; register mesin async dideklarasikan di fungsi [luar].
 */
export function kumpulkanFungsi(sumber) {
  const hasil = [];
  const jalan = (n, lingkup, luar) => {
    if (ts.isFunctionLike(n) && n.body) {
      const nama = new Set(n.parameters.map((p) => p.name.text));
      let jumlahTry = 0;
      telusur(
        n,
        (m) => {
          if (m.kind === K.TryStatement) jumlahTry++;
          if (m.kind === K.VariableDeclaration) nama.add(m.name.text);
        },
        (dalam) => dalam.kind === K.FunctionDeclaration && nama.add(dalam.name.text), // metode `t3(a){…}` bukan nama di sini
      );
      const mesin = cariMesin(n);
      lingkup = [...lingkup, nama];
      if (mesin || jumlahTry > 0) hasil.push({ fn: n, luar, mesin, jumlahTry, lingkup });
      luar = n;
    }
    tiapAnak(n, (x) => jalan(x, lingkup, luar));
  };
  jalan(sumber, [], undefined);
  return hasil;
}

/** Banyaknya blok catch di sebuah mesin async; tiap blok catch mengambil galatnya dengan `o.pop()`. */
export function hitungTangkap({ fn, mesin }) {
  let jumlah = 0;
  if (mesin?.penangan) telusur(fn, (n) => { if (pemilikPanggilan(n, "pop") === mesin.galat) jumlah++; });
  return jumlah;
}

// ---------------------------------------------------------------------------------------------- graf

/**
 * Pecah fungsi menjadi blok. Hasilnya `{ blok, masuk, kasus, konteks, isian, awal, dikembalikan }`: [kasus] memetakan label case ke
 * bloknya, [awal] isian tiap register saat fungsi mulai, [dikembalikan] simpul argumen `return A.x(q,r)` sebuah mesin.
 *
 * Isian: `{ id, reg, nilai }`; [nilai] null untuk parameter, dan `kosong: true` untuk register yang belum pernah diisi.
 */
export function buatGraf({ fn, luar, mesin, lingkup }) {
  const blok = [], kasus = new Map(), isian = [], awal = new Map(), dikembalikan = new Set();
  const milikMesin = new Set([mesin?.tujuan, mesin?.penangan, mesin?.titipan, mesin?.galat].filter(Boolean));
  const sasaranLompat = []; // loop, switch, dan pernyataan berlabel yang sedang dibuka
  let kini = null, tangkap = null, label;

  const blokBaru = () => {
    const b = { id: blok.length, isi: [], lanjut: new Set(), tangkap };
    blok.push(b);
    return b;
  };
  const tambah = (instruksi) => kini.isi.push(instruksi);
  const ke = (b) => { kini?.lanjut.add(b); };
  const catat = (reg, nilai, kosong = false) => {
    const d = { id: isian.length, reg, nilai, kosong };
    isian.push(d);
    return d;
  };
  const isi = (reg, nilai) => { if (awal.has(reg)) tambah({ op: "isi", reg, isian: catat(reg, nilai) }); };

  // Register dan isinya saat fungsi mulai.
  const angkaAwal = new Map();
  for (const f of mesin ? [luar, fn] : [fn]) {
    for (const p of f?.parameters ?? []) awal.set(p.name.text, catat(p.name.text, null));
    if (f) telusur(f, (n) => {
      if (n.kind !== K.VariableDeclaration) return;
      const reg = n.name.text;
      if (milikMesin.has(reg)) angkaAwal.set(reg, konstanta(n.initializer));
      else if (!awal.has(reg)) awal.set(reg, f !== fn && n.initializer ? catat(reg, n.initializer) : catat(reg, null, true));
    });
  }
  const konteks = { tujuan: angkaAwal.get(mesin?.tujuan) ?? null, penangan: angkaAwal.get(mesin?.penangan) ?? null, titipan: [] };

  function ekspresi(n) {
    if (!n || ts.isFunctionLike(n)) return;
    switch (n.kind) {
      case K.Identifier:
        // Register yang semua isiannya hilang tidak dideklarasikan, dan namanya tidak ikut diperpendek: `t3`.
        if (/^t\d+$/.test(n.text) && !lingkup.some((l) => l.has(n.text)) && !awal.has(n.text)) awal.set(n.text, catat(n.text, null, true));
        if (awal.has(n.text)) tambah({ op: "baca", reg: n.text, simpul: n });
        return;
      case K.PropertyAccessExpression:
        ekspresi(n.expression);
        return tambah({ op: "muat", simpul: n });
      case K.PropertyAssignment:
        return ekspresi(n.initializer);
      case K.ConditionalExpression:
        return cabang(n.condition, () => ekspresi(n.whenTrue), () => ekspresi(n.whenFalse));
      case K.PrefixUnaryExpression:
      case K.PostfixUnaryExpression:
        ekspresi(n.operand);
        if (n.operator === K.PlusPlusToken || n.operator === K.MinusMinusToken) tulis(n.operand, n, n);
        return;
      case K.BinaryExpression:
        if (pengisian(n)) return penugasan(n);
        if (n.operatorToken.kind === K.AmpersandAmpersandToken) return cabang(n.left, () => ekspresi(n.right), () => {});
        if (n.operatorToken.kind === K.BarBarToken) return cabang(n.left, () => {}, () => ekspresi(n.right));
        ekspresi(n.left);
        return ekspresi(n.right);
    }
    if (mesin?.titipan && pemilikPanggilan(n, "push") === mesin.titipan) return tambah({ op: "titip", label: konstanta(n.arguments[0]) });
    tiapAnak(n, ekspresi);
    if (n.kind === K.CallExpression || n.kind === K.NewExpression || n.kind === K.ElementAccessExpression) tambah({ op: "panggil" });
  }
  function penugasan(n) {
    const kiri = tanpaKurung(n.left);
    if (milikMesin.has(namaRegister(kiri))) return aturMesin(kiri.text, tanpaKurung(n.right));
    const biasa = n.operatorToken.kind === K.EqualsToken;
    if (!biasa) ekspresi(kiri);
    else if (kiri.kind !== K.Identifier) {
      ekspresi(kiri.expression);
      ekspresi(kiri.argumentExpression);
    }
    ekspresi(n.right);
    tulis(kiri, biasa ? n.right : n, n);
  }
  function tulis(sasaran, nilai, simpul) {
    sasaran = tanpaKurung(sasaran);
    if (sasaran.kind === K.Identifier) isi(sasaran.text, nilai);
    else if (sasaran.kind === K.PropertyAccessExpression) tambah({ op: "simpan", simpul, sasaran, nilai });
    else tambah({ op: "panggil" });
  }
  function aturMesin(nama, nilai) {
    if (nama === mesin.galat) return;
    if (nama === mesin.titipan) return tambah({ op: "titipan", label: (nilai.elements ?? []).map(konstanta) });
    if (nilai.kind === K.ConditionalExpression) return cabang(nilai.condition, () => aturMesin(nama, nilai.whenTrue), () => aturMesin(nama, nilai.whenFalse));
    if (pemilikPanggilan(nilai, "pop")) return tambah({ op: "ambil" });
    tambah({ op: nama === mesin.tujuan ? "tujuan" : "penangan", label: konstanta(nilai) });
  }

  /** Dua jalan yang bertemu lagi sesudahnya. */
  function cabang(uji, bilaBenar, bilaSalah) {
    const benar = blokBaru(), salah = blokBaru(), temu = blokBaru();
    kondisi(uji, benar, salah);
    kini = benar;
    bilaBenar();
    ke(temu);
    kini = salah;
    bilaSalah();
    ke(temu);
    kini = temu;
  }
  function kondisi(n, benar, salah) {
    n = tanpaKurung(n);
    if (n.kind === K.PrefixUnaryExpression && n.operator === K.ExclamationToken && konstanta(n) === null) return kondisi(n.operand, salah, benar);
    const op = n.kind === K.BinaryExpression ? n.operatorToken.kind : null;
    if (op === K.AmpersandAmpersandToken || op === K.BarBarToken) {
      const kanan = blokBaru();
      op === K.BarBarToken ? kondisi(n.left, benar, kanan) : kondisi(n.left, kanan, salah);
      kini = kanan;
      return kondisi(n.right, benar, salah);
    }
    ekspresi(n);
    // `if(r)`, `if(r==null)`, dan `if((r=x)!=null)` memastikan isi r di tiap cabangnya.
    const samaDengan = op === K.EqualsEqualsToken || op === K.EqualsEqualsEqualsToken;
    const bedaDengan = op === K.ExclamationEqualsToken || op === K.ExclamationEqualsEqualsToken;
    const kiri = samaDengan || bedaDengan ? tanpaKurung(n.left) : n;
    const reg = namaRegister(kiri) ?? (pengisian(kiri) ? namaRegister(kiri.left) : undefined);
    const nilai = samaDengan || bedaDengan ? konstanta(n.right) : "true";
    for (const [tujuan, bukan] of [[benar, bedaDengan], [salah, !bedaDengan]]) {
      if (nilai === null || !awal.has(reg)) { ke(tujuan); continue; }
      const b = blokBaru();
      b.isi.push(nilai === "true" && bukan ? { op: "tahu", reg, konstanta: "false", bukan: false } : { op: "tahu", reg, konstanta: nilai, bukan });
      b.lanjut.add(tujuan);
      ke(b);
    }
  }

  function pernyataan(n) {
    if (!n) return;
    kini ??= blokBaru(); // sesudah break atau return: tidak pernah dilewati
    const labelnya = label;
    label = undefined;
    switch (n.kind) {
      case K.Block:
        return n.statements.forEach(pernyataan);
      case K.EmptyStatement:
      case K.FunctionDeclaration:
        return;
      case K.ExpressionStatement:
        return ekspresi(n.expression);
      case K.VariableStatement:
        return deklarasi(n.declarationList);
      case K.IfStatement:
        return cabang(n.expression, () => pernyataan(n.thenStatement), () => pernyataan(n.elseStatement));
      case K.ReturnStatement:
        ekspresi(n.expression);
        if (mesin) for (const a of n.expression?.arguments ?? []) dikembalikan.add(a);
        return tutup("kembali");
      case K.ThrowStatement:
        ekspresi(n.expression);
        tambah({ op: "panggil" });
        return tutup();
      case K.BreakStatement:
      case K.ContinueStatement: {
        const jenis = n.kind === K.BreakStatement ? "putus" : "ulang";
        const t = sasaranLompat.findLast((s) => s[jenis] && (n.label ? s.label === n.label.text : !s.hanyaLabel))[jenis];
        if (t !== "mesin") ke(t);
        return tutup(t === "mesin" ? "lompat" : undefined);
      }
      case K.LabeledStatement: {
        label = n.label.text;
        if (n.statement.kind !== K.Block && n.statement.kind !== K.IfStatement) return pernyataan(n.statement);
        const sesudah = blokBaru();
        dalam({ label, putus: sesudah, hanyaLabel: true }, () => pernyataan(n.statement));
        ke(sesudah);
        kini = sesudah;
        return;
      }
      case K.SwitchStatement: {
        ekspresi(n.expression);
        const pangkal = kini, sesudah = blokBaru(), pilihan = n.caseBlock.clauses;
        kini = null;
        dalam({ label: labelnya, putus: sesudah }, () => {
          for (const c of pilihan) {
            const b = blokBaru();
            pangkal.lanjut.add(b);
            ke(b);
            kini = b;
            c.statements.forEach(pernyataan);
          }
        });
        ke(sesudah);
        if (!pilihan.some((c) => c.kind === K.DefaultClause)) pangkal.lanjut.add(sesudah);
        kini = sesudah;
        return;
      }
      case K.TryStatement:
        return coba(n);
      default:
        return loop(n, labelnya);
    }
  }
  function tutup(akhir) {
    kini.akhir = akhir;
    kini = null;
  }
  function dalam(sasaran, kerja) {
    label = undefined;
    sasaranLompat.push(sasaran);
    kerja();
    sasaranLompat.pop();
  }
  function deklarasi(daftar) {
    for (const d of daftar.declarations) {
      if (!d.initializer) continue;
      ekspresi(d.initializer);
      isi(d.name.text, d.initializer);
    }
  }
  function loop(n, labelnya) {
    const tiap = n.kind === K.ForInStatement || n.kind === K.ForOfStatement;
    if (!tiap && ![K.ForStatement, K.WhileStatement, K.DoStatement].includes(n.kind)) throw new Error(`Pernyataan ${K[n.kind]} belum dikenal.`);
    const awalLoop = n.kind === K.ForStatement ? n.initializer : undefined;
    if (awalLoop) awalLoop.kind === K.VariableDeclarationList ? deklarasi(awalLoop) : ekspresi(awalLoop);
    if (tiap) ekspresi(n.expression);
    const uji = blokBaru(), badan = blokBaru(), ulang = blokBaru(), sesudah = blokBaru();
    ke(n.kind === K.DoStatement ? badan : uji);
    kini = uji;
    const syarat = tiap ? undefined : n.kind === K.ForStatement ? n.condition : n.expression;
    if (syarat) kondisi(syarat, badan, sesudah);
    else {
      ke(badan);
      if (tiap) ke(sesudah);
    }
    kini = badan;
    if (tiap) isi((n.initializer.declarations?.[0].name ?? tanpaKurung(n.initializer)).text, n.initializer);
    dalam({ label: labelnya, putus: sesudah, ulang }, () => pernyataan(n.statement));
    ke(ulang);
    kini = ulang;
    ekspresi(n.incrementor);
    ke(uji);
    kini = sesudah;
  }
  /** `try` biasa, yang tidak memuat await. Di awal catch dan finally isi kotak dianggap tidak diketahui, seperti di dart2js. */
  function coba(n) {
    const luarnya = tangkap, sesudah = blokBaru();
    const akhirnya = n.finallyBlock ? Object.assign(blokBaru(), { lupa: true }) : null;
    tangkap = akhirnya ?? luarnya;
    const tangkapan = n.catchClause ? Object.assign(blokBaru(), { lupa: true }) : null;
    tangkap = tangkapan ?? tangkap;
    const badan = blokBaru();
    ke(badan);
    kini = badan;
    tambah({ op: "panggil" }); // jalan ke catch selalu ada, juga bila badan try-nya kosong
    pernyataan(n.tryBlock);
    ke(akhirnya ?? sesudah);
    if (tangkapan) {
      tangkap = akhirnya ?? luarnya;
      kini = tangkapan;
      isi(n.catchClause.variableDeclaration?.name.text, n.catchClause);
      pernyataan(n.catchClause.block);
      ke(akhirnya ?? sesudah);
    }
    tangkap = luarnya;
    if (akhirnya) {
      kini = akhirnya;
      pernyataan(n.finallyBlock);
      ke(sesudah);
    }
    kini = sesudah;
  }

  const masuk = blokBaru();
  if (mesin) {
    sasaranLompat.push({ label: mesin.label, putus: "mesin", ulang: "mesin" });
    for (const c of mesin.sakelar.caseBlock.clauses) {
      const b = Object.assign(blokBaru(), { awalCase: true });
      kasus.set(c.expression ? konstanta(c.expression) : "default", b);
      ke(b);
      kini = b;
      for (const p of fn.parameters) isi(p.name.text, c); // hasil await, nilainya baru di tiap case
      c.statements.forEach(pernyataan);
    }
  } else {
    kini = masuk;
    fn.body.kind === K.Block ? pernyataan(fn.body) : ekspresi(fn.body);
  }
  return { blok, masuk, kasus, konteks, isian, awal, dikembalikan };
}

// ---------------------------------------------------------------------------------------------- menelusuri graf

const FINALLY_BERSARANG = 4; // sedalam ini tujuan finally diingat; sisanya hanya titipan basi dari finally yang melempar galat
const GERAK = {
  tujuan: (kx, x) => ({ ...kx, tujuan: x.label }),
  penangan: (kx, x) => ({ ...kx, penangan: x.label }),
  titip: (kx, x) => ({ ...kx, titipan: [...kx.titipan, x.label].slice(-FINALLY_BERSARANG) }),
  titipan: (kx, x) => ({ ...kx, titipan: x.label }),
  ambil: (kx) => ({ ...kx, tujuan: kx.titipan.at(-1) ?? null, titipan: kx.titipan.slice(0, -1) }),
};
const BISA_GALAT = new Set(["panggil", "muat", "simpan"]);

/** Gabungan dua keadaan `Map(register -> Set)`; mengembalikan [a] sendiri bila [b] tidak menambah apa-apa. */
function gabung(a, b) {
  if (!a) return b;
  let hasil = a;
  for (const [reg, baru] of b) {
    const lama = a.get(reg);
    const tambahan = [...baru].filter((x) => !lama?.has(x));
    if (tambahan.length === 0) continue;
    if (hasil === a) hasil = new Map(a);
    hasil.set(reg, new Set([...(lama ?? []), ...tambahan]));
  }
  return hasil;
}

/**
 * Jalankan `langkah(instruksi, keadaan, konteks)` di semua titik yang bisa dilewati, sampai keadaannya tidak bertambah lagi.
 * Titik dibedakan menurut blok dan konteks mesinnya: case tujuan, case catch yang aktif, dan titipan finally. Jalan ke catch
 * membawa keadaan tepat sebelum tiap instruksi yang bisa melempar galat.
 */
export function alirkan({ masuk, kasus, konteks }, mula, langkah, sebelumBlok = (_, st) => st) {
  const titik = new Map(), antrean = new Set();
  const kirim = (b, kx, st) => {
    if (!b) return;
    if (b.awalCase) kx = { ...kx, tujuan: null };
    const kunci = [b.id, kx.penangan, kx.tujuan, ...kx.titipan].join();
    const t = titik.get(kunci) ?? { b, kx, st: undefined };
    const baru = gabung(t.st, sebelumBlok(b, st));
    if (baru === t.st) return;
    t.st = baru;
    titik.set(kunci, t);
    antrean.add(t);
  };
  kirim(kasus.get(konteks.tujuan) ?? masuk, konteks, mula);
  for (const t of antrean) {
    antrean.delete(t);
    let { b, kx, st } = t;
    const galat = [];
    for (const x of b.isi) {
      if (GERAK[x.op]) {
        kx = GERAK[x.op](kx, x);
        continue;
      }
      if (BISA_GALAT.has(x.op) && (galat.at(-1)?.kx !== kx || galat.at(-1).st !== st)) galat.push({ kx, st });
      st = langkah(x, st, kx);
    }
    // `return` tanpa tujuan mengakhiri fungsi async; case catch yang masih tercatat di p tidak berlaku lagi untuknya.
    if (b.akhir !== "kembali" || kx.tujuan !== null) for (const g of galat) kirim(b.tangkap ?? kasus.get(g.kx.penangan), g.kx, g.st);
    if (b.akhir && kx.tujuan !== null) kirim(kasus.get(kx.tujuan), kx, st);
    for (const l of b.lanjut) kirim(l, kx, st);
  }
}
