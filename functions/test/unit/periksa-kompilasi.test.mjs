// Pemeriksa hasil kompilasi portal (apps/portal/tool/periksa-kompilasi.mjs). Potongan di bawah adalah keluaran asli dart2js
// 3.13.3 untuk kode Dart yang sama bentuknya dengan pindai QR absen seminar sebelum diperbaiki.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { cariSalahKompilasi } from "../../../apps/portal/tool/periksa-kompilasi.mjs";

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

/** `-O0`, kode Dart yang sama. */
const SALAH_O0 = `asli$body$Halaman() {
      var $async$asli$0 = A._wrapJsFunctionForAsync(function($async$errorCode, $async$result) {
        if ($async$errorCode === 1) {
          $async$errorStack.push($async$result);
          $async$goto = $async$handler;
        }
        for (;;)
          switch ($async$goto) {
            case 0:
              t1 = {};
              t2 = $async$self.pid;
              id = t2;
              t1.galat = null;
              $async$handler = 4;
              $async$goto = 7;
              return A._asyncAwait($async$self.muat.call$1(id), $async$asli$0);
            case 7:
              program = $async$result;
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
              if (t2 != null || program == null) {
                $async$goto = 1;
                break;
              }
            case 1:
              return A._asyncReturn($async$returnValue, $async$completer);
            case 2:
              return A._asyncRethrow($async$errorStack.at(-1), $async$completer);
          }
      });`;

test("register sisa catch yang dibaca sesudah try dilaporkan, di -O4 dan -O0", () => {
  for (const [nama, js, register, kotak] of [
    ["O4", SALAH_O4, "h", "i.a"],
    ["O0", SALAH_O0, "t2", "t1.galat"],
  ]) {
    const { jumlahAsync, temuan } = cariSalahKompilasi(js);
    assert.equal(jumlahAsync, 1, nama);
    assert.equal(temuan.length, 1, nama);
    assert.equal(temuan[0].register, register, nama);
    assert.equal(temuan[0].kotak, kotak, nama);
  }
});

test("kotak yang dibaca ulang, dan register yang ditulis lagi, tidak dilaporkan", () => {
  const dariKotak = SALAH_O4.replace("if(h!=null||", "if(i.a!=null||");
  assert.notEqual(dariKotak, SALAH_O4);
  assert.deepEqual(cariSalahKompilasi(dariKotak).temuan, []);
  const ditulisLagi = SALAH_O4.replace("if(h!=null||", "h=i.a\nif(h!=null||");
  assert.deepEqual(cariSalahKompilasi(ditulisLagi).temuan, []);
});

test("string dan komentar berisi kurung kurawal tidak mengacaukan batas fungsi", () => {
  const { jumlahAsync, temuan } = cariSalahKompilasi(`x="}}}{";// }}}\n${SALAH_O4}\ny='{"a":"\\'}"}'\n${SALAH_O0}`);
  assert.equal(jumlahAsync, 2);
  assert.equal(temuan.length, 2);
});

test("build produksi menjalankan pemeriksa ini sesudah flutter build", () => {
  const skrip = readFileSync(new URL("../../../apps/portal/tool/build-produksi.sh", import.meta.url), "utf8");
  const build = skrip.indexOf("flutter build web --release");
  const periksa = skrip.indexOf("node tool/periksa-kompilasi.mjs build/web/main.dart.js");
  assert.ok(build > 0 && periksa > build);
});
