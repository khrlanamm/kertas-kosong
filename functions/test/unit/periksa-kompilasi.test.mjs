// Dua lapis penjaga cacat dart2js yang dijelaskan di apps/portal/tool/periksa-kompilasi.mjs: pemindai hasil kompilasi, yang
// berjalan di build produksi, dan pencari polanya di kode Dart (bantu-dart.mjs), yang berjalan di sini untuk seluruh portal.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { cariSalahKompilasi, PENGECUALIAN } from "../../../apps/portal/tool/periksa-kompilasi.mjs";
import { cariPolaDart, uraikanDart } from "../bantu-dart.mjs";
import { BENTUK } from "../fixtures/salah-kompilasi.mjs";

const AKAR = fileURLToPath(new URL("../../..", import.meta.url));

// Dua potongan pertama adalah keluaran asli dart2js 3.13.3 untuk kode Dart yang sama bentuknya dengan pindai QR absen seminar
// sebelum diperbaiki. Bentuk yang lain ada di fixtures/salah-kompilasi.mjs.

/** `-O4`: `galat` ditangkap closure (kotak `i.a`) dan diisi di catch; `h` di jalur sukses masih berisi id program. */
const SALAH_O4 = `a1(){var s=0,r=A.ab(t.H),q,p=2,o=[],n=this,m,l,k,j,i,h,g
var $async$t=A.ac(function(a,b){if(a===1){o.push(b)
s=p}for(;;)switch(s){case 0:i={}
h=n.a
h.toString
m=h
new A.aN(n).$0()
l=null
i.a=null
p=4
s=7
return A.a5(n.b.$1(m),$async$t)
case 7:l=b
p=2
s=6
break
case 4:p=3
g=o.pop()
k=A.F(g)
h=i.a=k
s=6
break
case 3:s=2
break
case 6:new A.aO(n).$0()
if(h!=null||l==null||l.a){new A.aP(i,n).$0()
n.e="SALAH ("+A.j(n.c)+")"
s=1
break}n.e="BENAR "+A.j(m)
case 1:return A.a7(q,r)
case 2:return A.a6(o.at(-1),r)}})
return A.a8($async$t,r)}`;

/** `-O0`, bentuk yang sama. */
const SALAH_O0 = `asli$body(d) {
      var $async$goto = 0,
        $async$completer = A._makeAsyncAwaitCompleter(type$.void),
        $async$returnValue, $async$handler = 2, $async$errorStack = [], id, isi, e, exception, t1, t2, $async$exception;
      var $async$asli = A._wrapJsFunctionForAsync(function($async$errorCode, $async$result) {
        if ($async$errorCode === 1) {
          $async$errorStack.push($async$result);
          $async$goto = $async$handler;
        }
        for (;;)
          switch ($async$goto) {
            case 0:
              t1 = {};
              t2 = d.id;
              t2.toString;
              id = t2;
              isi = null;
              t1.galat = null;
              $async$handler = 4;
              $async$goto = 7;
              return A._asyncAwait(d.muat$1(id), $async$asli);
            case 7:
              isi = $async$result;
              $async$handler = 2;
              $async$goto = 6;
              break;
            case 4:
              $async$handler = 3;
              $async$exception = $async$errorStack.pop();
              e = A.unwrapException($async$exception);
              t2 = t1.galat = e;
              $async$goto = 6;
              break;
            case 3:
              $async$goto = 2;
              break;
            case 6:
              if (t2 != null || isi == null) {
                d.setState$1(new A.asli_closure(t1, d));
                $async$goto = 1;
                break;
              }
              d.catat$1("BENAR " + isi + " " + A.S(id));
            case 1:
              return A._asyncReturn($async$returnValue, $async$completer);
            case 2:
              return A._asyncRethrow($async$errorStack.at(-1), $async$completer);
          }
      });
      return A._asyncStartSync($async$asli, $async$completer);
    }`;

/** Metode [metode] di letaknya yang asli di main.dart.js. */
const js = (...metode) => `(function dartProgram(){var A={${metode.join(",\n")}}})()`;
const periksa = (...metode) => cariSalahKompilasi(js(...metode));
/** SALAH_O4 dengan satu bagian diganti. */
const ubah = (lama, baru) => {
  assert.ok(SALAH_O4.includes(lama), lama);
  return SALAH_O4.replace(lama, () => baru);
};

describe("hasil kompilasi", () => {
  test("register sisa catch yang dibaca sesudah try dilaporkan, di -O4 dan -O0", () => {
    for (const [nama, metode, register, kotak] of [
      ["O4", SALAH_O4, "h", "i.a"],
      ["O0", SALAH_O0, "t2", "t1.galat"],
    ]) {
      const { jumlahAsync, jumlahTangkap, temuan } = periksa(metode);
      assert.deepEqual([jumlahAsync, jumlahTangkap], [1, 1], nama);
      assert.equal(temuan.length, 1, nama);
      assert.equal(temuan[0].register, register, nama);
      assert.equal(temuan[0].kotak, kotak, nama);
    }
  });

  for (const b of BENTUK) {
    test(`${b.salah ? "dilaporkan" : "tidak dilaporkan"}: ${b.nama}`, () => {
      const { jumlahAsync, jumlahTangkap, jumlahTry, temuan } = periksa(b.js);
      assert.ok(jumlahTangkap > 0 || jumlahTry > 0, "blok catch-nya tidak dikenali");
      assert.equal(jumlahAsync, /\b(async|sync)\b/.test(b.dart) ? 1 : 0);
      assert.equal(temuan.length > 0, b.salah, JSON.stringify(temuan));
    });
  }

  test("register yang tidak dideklarasikan tetap dikenali bila ada metode bernama sama", () => {
    const { js: metode } = BENTUK.find((b) => b.nama === "registerTakDikenal");
    const [, nama] = /=(t\d+)\b/.exec(metode);
    assert.ok(periksa(`${nama}(a){return a}`, metode).temuan.some((t) => t.register === nama && t.kotak === null));
  });

  test("kotak yang dibaca ulang, dan register yang ditulis lagi, tidak dilaporkan", () => {
    assert.deepEqual(periksa(ubah("if(h!=null||", "if(i.a!=null||")).temuan, []);
    assert.deepEqual(periksa(ubah("if(h!=null||", "h=i.a\nif(h!=null||")).temuan, []);
  });

  test("jalur sukses yang ikut mengisi registernya tidak dilaporkan", () => {
    for (const isian of ["h=null", "h=i.a=null", "i.a=null\nh=null"]) assert.deepEqual(periksa(ubah("case 7:l=b", `case 7:l=b\n${isian}`)).temuan, [], isian);
  });

  test("string dan komentar berisi kurung kurawal tidak mengacaukan batas fungsi", () => {
    const luar = cariSalahKompilasi(`x="}}}{";// }}}\n${js(SALAH_O4)}\ny='{"a":"\\'}"}'\n${js(SALAH_O0)}`);
    assert.equal(luar.jumlahAsync, 2);
    assert.equal(luar.temuan.length, 2);
    // Di dalam badan fungsi, sebelum blok catch.
    for (const isi of [`l="}}}{"`, `l='{"a":"\\'}"}'`, "l=null // }}}", "/* }}} */l=null", "l=/[}\"'`]}/", "l=`}${n.d}}`"]) {
      const { jumlahTangkap, temuan } = periksa(ubah("l=null", isi));
      assert.equal(jumlahTangkap, 1, isi);
      assert.deepEqual(temuan.map((t) => `${t.register} ${t.kotak}`), ["h i.a"], isi);
    }
  });

  test("temuan yang dikecualikan keluar dari daftar beserta alasannya, dan hanya di fungsi yang cocok", () => {
    const kecuali = [{ potongan: "SALAH (", alasan: "sudah dicoba di browser" }];
    const { temuan, dikecualikan } = cariSalahKompilasi(js(SALAH_O4, SALAH_O0), kecuali);
    assert.deepEqual(temuan.map((t) => t.register), ["t2"]);
    assert.deepEqual(dikecualikan.map((t) => [t.register, t.alasan]), [["h", "sudah dicoba di browser"]]);
    for (const p of PENGECUALIAN) assert.ok(p.potongan?.trim() && p.alasan?.trim(), `pengecualian perlu potongan dan alasan: ${JSON.stringify(p)}`);
  });

  test("build produksi menjalankan pemeriksa ini sesudah flutter build", () => {
    const skrip = readFileSync(join(AKAR, "apps/portal/tool/build-produksi.sh"), "utf8");
    const build = skrip.indexOf("flutter build web --release");
    const periksa = skrip.indexOf("node tool/periksa-kompilasi.mjs build/web/main.dart.js build/web/main.dart.js_*.part.js");
    assert.ok(build > 0 && periksa > build);
  });
});

describe("perintah node tool/periksa-kompilasi.mjs", () => {
  const sementara = mkdtempSync(join(tmpdir(), "periksa-kompilasi-"));
  after(() => rmSync(sementara, { recursive: true, force: true }));
  const berkas = join(sementara, "main.dart.js");
  const BERSIH = ubah("if(h!=null||", "if(i.a!=null||");

  function jalankan(isi, akar = AKAR) {
    writeFileSync(berkas, isi);
    // Tanpa NODE_PATH dan folder rumah, supaya paket yang terpasang di komputer ini tidak ikut terpakai.
    const env = { ...process.env, NODE_PATH: "", HOME: sementara };
    const { status, stdout, stderr } = spawnSync(process.execPath, [join(akar, "apps/portal/tool/periksa-kompilasi.mjs"), berkas], { encoding: "utf8", env });
    return { status, stdout, stderr };
  }
  /** Salinan alatnya di repo tiruan; [ubahAlat] mengubah isi periksa-kompilasi.mjs. */
  function salinAlat(nama, ubahAlat = (teks) => teks) {
    const akar = join(sementara, nama), alat = join(akar, "apps/portal/tool");
    mkdirSync(alat, { recursive: true });
    cpSync(join(AKAR, "apps/portal/tool/alur-dart2js.mjs"), join(alat, "alur-dart2js.mjs"));
    writeFileSync(join(alat, "periksa-kompilasi.mjs"), ubahAlat(readFileSync(join(AKAR, "apps/portal/tool/periksa-kompilasi.mjs"), "utf8")));
    return akar;
  }

  test("0 bila bersih, dengan jumlah yang diperiksa", () => {
    const { status, stdout, stderr } = jalankan(js(BERSIH));
    assert.deepEqual([status, stderr], [0, ""]);
    assert.equal(stdout, "Pola cacat tidak ditemukan (1 fungsi async, 1 blok catch di dalamnya, dan 0 try lainnya diperiksa).\n");
  });

  test("1 bila ada temuan", () => {
    const { status, stdout, stderr } = jalankan(js(SALAH_O4));
    assert.deepEqual([status, stdout], [1, ""]);
    assert.match(stderr, /i\.a salah dibaca lewat h: /);
  });

  test("1 bila tidak ada fungsi async atau blok catch yang dikenali", () => {
    const tanpaTumpukan = BERSIH.replace("o.push(b)", "o=b").replace("=o.pop()", "=o");
    for (const [isi, jumlah] of [
      ["A={a(){return 1}}", "0 fungsi async, 0 blok catch"],
      [js(tanpaTumpukan), "1 fungsi async, 0 blok catch"],
    ]) {
      const { status, stdout, stderr } = jalankan(isi);
      assert.deepEqual([status, stdout], [1, ""], jumlah);
      assert.ok(stderr.includes(`hanya mengenali ${jumlah}`), stderr);
    }
  });

  test("beberapa berkas: bagian yang dimuat belakangan ikut diperiksa, dan boleh tanpa fungsi async", () => {
    const bagian = [["main.dart.js_1.v1.part.js", "A={a(){return 1}}"], ["main.dart.js_2.v1.part.js", js(BERSIH)]].map(([nama, isi]) => {
      writeFileSync(join(sementara, nama), isi);
      return join(sementara, nama);
    });
    writeFileSync(berkas, js(BERSIH));
    const alat = join(AKAR, "apps/portal/tool/periksa-kompilasi.mjs");
    const periksa = (...daftar) => spawnSync(process.execPath, [alat, ...daftar], { encoding: "utf8" });
    const bersih = periksa(berkas, ...bagian);
    assert.deepEqual([bersih.status, bersih.stderr], [0, ""]);
    assert.equal(bersih.stdout, "Pola cacat tidak ditemukan (2 fungsi async, 2 blok catch di dalamnya, dan 0 try lainnya diperiksa).\n");
    writeFileSync(bagian[1], js(SALAH_O4));
    const salah = periksa(berkas, ...bagian);
    assert.deepEqual([salah.status, salah.stdout], [1, ""]);
    assert.ok(salah.stderr.startsWith(`${bagian[1]}: i.a salah dibaca lewat h: `), salah.stderr);
    // Berkas utamanya sendiri selalu punya fungsi async: tanpa itu bentuk keluarannya tidak dikenali.
    writeFileSync(berkas, "A={a(){return 1}}");
    assert.match(periksa(berkas, ...bagian).stderr, /main\.dart\.js: hanya mengenali 0 fungsi async/);
  });

  test("1 bila berkasnya bukan JavaScript yang sah", () => {
    const { status, stderr } = jalankan(js(BERSIH).slice(0, -5));
    assert.equal(status, 1);
    assert.match(stderr, /Bukan JavaScript yang sah/);
  });

  test("1 bila pengurai JavaScript belum dipasang", () => {
    const { status, stdout, stderr } = jalankan(js(BERSIH), salinAlat("tanpa-pengurai"));
    assert.deepEqual([status, stdout], [1, ""]);
    assert.match(stderr, /paket typescript\) tidak ditemukan\. Jalankan "npm install" di functions/);
  });

  test("pengecualian yang terpakai dicetak", () => {
    const akar = salinAlat("dengan-pengecualian", (teks) => {
      assert.ok(teks.includes("export const PENGECUALIAN = ["));
      return teks.replace("export const PENGECUALIAN = [", 'export const PENGECUALIAN = [{ potongan: "SALAH (", alasan: "contoh" },');
    });
    symlinkSync(join(AKAR, "functions"), join(akar, "functions"));
    const { status, stdout } = jalankan(js(SALAH_O4), akar);
    assert.equal(status, 0);
    assert.match(stdout, /dikecualikan, i\.a salah dibaca lewat h\. Alasan: contoh\n/);
  });
});

describe("kode Dart", () => {
  const nama = (dart) => cariPolaDart(dart).map((x) => x.nama);

  test("semua bentuk yang salah dikompilasi dikenali di kode Dart-nya", () => {
    // Kolom objek hanya dijaga pemindai hasil kompilasi. Sisanya ditolak juga bila hasil kompilasinya kebetulan benar, karena
    // benar tidaknya bergantung pada hal kecil di sekitarnya.
    const lolos = BENTUK.filter((b) => nama(b.dart).length === 0).map((b) => b.nama);
    assert.deepEqual(lolos, ["kolomObjek", "tanpaClosure"]);
  });

  /** Badan fungsi dengan `galat` yang dipakai closure; [isi] diletakkan sesudah deklarasinya. */
  const fungsi = (isi) => `Future<void> f(D d) async { Object? galat; ${isi} d.setState(() => d.lihat(galat)); }`;

  test("cara mengisi dan membaca yang lain juga dikenali", () => {
    for (const isi of [
      "try { await d.a(); } catch (e) { galat = e; } d.lihat('$galat');",
      "try { await d.a(); } catch (e) { galat ??= e; } d.lihat('ada ${d.b(galat)}');",
      "try { await d.a(); } on Exception catch (e, s) { d.catat(s); } on Error { galat = 1; } return galat == null ? null : d.b();",
      "try { await d.a(); } catch (_) {} finally { galat = null; } d.simpan(isi: galat);",
      "try { d.b() ? galat = 1 : null; } catch (e) { return; } if (galat != null) d.b();",
      "try { for (final x in d.c) { galat = x; } } catch (e) { return; } switch (galat) { case null: d.b(); }",
      "for (final x in d.c) { try { await d.a(); } catch (e) { if (d.b()) galat = e; } if (d.n > galat) d.b(); }",
      "try { try { await d.a(); } finally { galat = 1; } d.b(galat); } catch (e) { return; }",
    ]) assert.deepEqual([...new Set(nama(fungsi(isi)))], ["galat"], isi);
    assert.deepEqual(nama(`void f(D d, {int n = 0}) { try { d.a(); } catch (e) { n++; } d.b(n); d.c(() => n); }`), ["n"]);
    // Variabel kedua dan seterusnya dalam satu deklarasi.
    for (const awal of [
      "Object? hasil, galat;",
      "var hasil = 0, galat = 0;",
      "if (d.x) { d.b(); } Map<String, int> hasil = {'a': 1}, lain = {}, galat = {};",
      "final a = [for (final x in d.c) x]; late final int hasil, galat;",
    ]) {
      const isi = `Future<void> f(D d) async { ${awal} try { await d.a(); } catch (e) { galat = e; } if (galat != null) d.b(); d.c(() => d.lihat(hasil, galat)); }`;
      assert.deepEqual(nama(isi), ["galat"], awal);
    }
  });

  test("kode yang tidak salah dikompilasi tidak dituduh", () => {
    for (const isi of [
      "try { galat = await d.a(); } catch (e) { return; } if (galat != null) d.b();", // selalu diisi di badan try
      "try { await d.a(); } catch (e) { galat = e; }", // sesudahnya hanya dibaca closure
      "try { await d.a(); } catch (e) { d.galat = e; } if (galat != null) d.b();", // kolom milik objek lain
      "try { await d.a(); } catch (e) { final galat = e; d.b(galat); } if (galat != null) d.b();", // variabel lain
      "try { await d.a(); } catch (e) { d.c((galat) { galat = e; }); } if (galat != null) d.b();", // parameter closure
      "try { await d.a(); } catch (e) { galat = e; } d.b(galat: 1, x: d.galat);", // hanya nama argumen dan kolom
      "try { await d.a(); } catch (e) { galat = e; } d.b(r'$galat', 'galat', \"\\$galat\"); // galat\n /* galat */",
      "try { await d.a(); } catch (e) { d.b('galat = 1; }'); } if (galat != null) d.b();",
    ]) assert.deepEqual(nama(fungsi(isi)), [], isi);
    // Isi himpunan sesudah koma bukan deklarasi; variabel di berkas dan kolom kelas juga tidak diperiksa.
    assert.deepEqual(nama(`int a = 0, galat = 0; void f(D d) { final x = 1; try { d.a(); } catch (e) { galat = 1; } d.b({x, galat}); d.c(() => galat); }`), []);
    assert.deepEqual(nama(`class A { int a = 0, galat = 0; void f(D d) { try { d.a(); } catch (e) { galat = 1; } d.b(galat); d.c(() => galat); } }`), []);
    const tanpaClosure = "final teks = switch (galat) { A(:final x) => x, _ => galat }; d.b(teks);";
    assert.deepEqual(nama(`void f(D d) { Object? galat; try { d.a(); } catch (e) { galat = e; } ${tanpaClosure} }`), []);
    assert.deepEqual(nama(`class A { Object? galat; void f(D d) { try { d.a(); } catch (e) { galat = e; } d.b(galat); d.c(() => galat); } }`), []);
  });

  test("tidak ada di kode portal", () => {
    const lib = join(AKAR, "apps/portal/lib"), temuan = [];
    let jumlahTry = 0, perkiraan = 0; // supaya pengurai yang tersesat di tengah berkas tidak dikira bersih
    for (const f of readdirSync(lib, { recursive: true }).filter((f) => f.endsWith(".dart"))) {
      const dart = readFileSync(join(lib, f), "utf8");
      jumlahTry += uraikanDart(dart).filter((x) => x.teks === "try").length;
      perkiraan += dart.match(/^[^/'"\n]*\btry \{/gm)?.length ?? 0;
      for (const x of cariPolaDart(dart)) temuan.push(`apps/portal/lib/${f}:${dart.slice(0, x.letak).split("\n").length}: ${x.nama}`);
    }
    assert.ok(perkiraan > 100 && jumlahTry >= perkiraan, `${jumlahTry} try diuraikan, perkiraan ${perkiraan}`);
    assert.deepEqual(temuan, [], "Variabel ini ditangkap closure, diisi di dalam try/catch, lalu dibaca sesudahnya: dart2js bisa salah mengompilasinya (lihat apps/portal/tool/periksa-kompilasi.mjs).");
  });
});
