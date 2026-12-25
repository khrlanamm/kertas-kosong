// Bahan tes periksa-kompilasi.mjs: kode Dart dan keluaran aslinya dari `dart compile js -O4` (Dart 3.13.3), per bentuk try/catch.
// `salah` diambil dari hasil menjalankannya: true bila keluarannya di JavaScript berbeda dari di Dart VM.
//
// `D` di kode Dart: `muat` melempar galat atau mengembalikan teks sesudah await, `lihat` mencatat, `setState` langsung memanggil
// closure-nya. Fungsi JavaScript-nya berupa metode; bungkus dengan `A={…}` sebelum diurai.
export const BENTUK = [
  {
    nama: "kolomObjek",
    // kolom milik objek, try tanpa await
    salah: true,
    dart: `
void kolomObjek() {
  kode = 0;
  try {
    if (dua) throw StateError('x');
  } catch (e) {
    kode = 5;
  }
  lihat('kode $kode');
}`,
    js: `
aS(){var s,r,q=this
q.d=0
try{if((q.b&2)!==0){s=A.J("x")
throw A.f(s)}}catch(r){s=q.d=5}q.e.push("kode "+s)}`,
  },
  {
    nama: "keluarDini",
    // catch bisa keluar dari fungsi
    salah: true,
    dart: `
Future<void> keluarDini(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
  } catch (e) {
    galat = e;
    if (!d.aktif) return;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hK(a){var s=0,r=A.q(t.H),q,p=2,o=[],n,m,l,k,j,i
var $async$cG=A.m(function(b,c){if(b===1){o.push(c)
s=p}for(;;)switch(s){case 0:k={}
j=a.a
j.toString
n=j
k.a=null
p=4
s=7
return A.h(a.j(n),$async$cG)
case 7:p=2
s=6
break
case 4:p=3
i=o.pop()
m=A.e(i)
j=k.a=m
if((a.b&4)!==0){s=1
break}s=6
break
case 3:s=2
break
case 6:if(j!=null)a.e.push("ada")
new A.cH(k,a).$0()
case 1:return A.o(q,r)
case 2:return A.n(o.at(-1),r)}})
return A.p($async$cG,r)}`,
  },
  {
    nama: "tungguSesudahIsi",
    // await di dalam catch, sesudah pengisian
    salah: true,
    dart: `
Future<void> tungguSesudahIsi(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
  } catch (e) {
    galat = e;
    await null;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hY(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j,i
var $async$bf=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:k={}
j=a.a
j.toString
o=j
k.a=null
q=3
s=6
return A.h(a.j(o),$async$bf)
case 6:q=1
s=5
break
case 3:q=2
i=p.pop()
n=A.e(i)
j=k.a=n
l=A.bP(null,t.P)
s=7
return A.h(l,$async$bf)
case 7:s=5
break
case 2:s=1
break
case 5:if(j!=null)a.e.push("ada")
new A.cY(k,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$bf,r)}`,
  },
  {
    nama: "tungguSebelumIsi",
    // await di dalam catch, sebelum pengisian
    salah: true,
    dart: `
Future<void> tungguSebelumIsi(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
  } catch (e) {
    await null;
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hX(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j
var $async$be=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
o=k
l.a=null
q=3
s=6
return A.h(a.j(o),$async$be)
case 6:q=1
s=5
break
case 3:q=2
j=p.pop()
n=A.e(j)
k=A.bP(null,t.P)
s=7
return A.h(k,$async$be)
case 7:k=l.a=n
s=5
break
case 2:s=1
break
case 5:if(k!=null)a.e.push("ada")
new A.cX(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$be,r)}`,
  },
  {
    nama: "diDalamIf",
    // try di dalam if
    salah: true,
    dart: `
Future<void> diDalamIf(D d) async {
  final id = d.id!;
  Object? galat;
  if (d.aktif) {
    try {
      await d.muat(id);
    } catch (e) {
      galat = e;
    }
    if (galat != null) d.lihat('ada');
  }
  d.setState(() => d.lihat(galat));
}`,
    js: `
hy(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j
var $async$cu=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
o=k
l.a=null
s=(a.b&4)===0?2:3
break
case 2:q=5
s=8
return A.h(a.j(o),$async$cu)
case 8:q=1
s=7
break
case 5:q=4
j=p.pop()
n=A.e(j)
k=l.a=n
s=7
break
case 4:s=1
break
case 7:if(k!=null)a.e.push("ada")
case 3:new A.cv(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cu,r)}`,
  },
  {
    nama: "duaLabelBerurutan",
    // `if` yang memuat await di antara try dan pembacaannya
    salah: true,
    dart: `
Future<void> duaLabelBerurutan(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
  } catch (e) {
    galat = e;
  }
  if (d.dua) await d.muat(id).catchError((_) => '');
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hB(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j,i,h,g,f,e
var $async$ba=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:g={}
f=a.a
f.toString
o=f
g.a=null
q=3
s=6
return A.h(a.j(o),$async$ba)
case 6:q=1
s=5
break
case 3:q=2
e=p.pop()
n=A.e(e)
f=g.a=n
s=5
break
case 2:s=1
break
case 5:s=(a.b&2)!==0?7:8
break
case 7:l=a.j(o)
k=new A.cA()
j=l.$ti
i=$.b
h=new A.c(i,j)
if(i!==B.a)k=A.dQ(k,i)
l.B(new A.A(h,2,null,k,j.i("A<1,1>")))
s=9
return A.h(h,$async$ba)
case 9:case 8:if(f!=null)a.e.push("ada")
new A.cB(g,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$ba,r)}`,
  },
  {
    nama: "diDalamLoop",
    // try di dalam loop
    salah: true,
    dart: `
Future<void> diDalamLoop(D d) async {
  for (final id in [d.id!, 'b']) {
    Object? galat;
    try {
      await d.muat(id);
    } catch (e) {
      galat = e;
    }
    if (galat != null) d.lihat('ada');
    d.setState(() => d.lihat(galat));
  }
}`,
    js: `
hz(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j,i,h,g
var $async$cw=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:h=a.a
h.toString
h=[h,"b"]
m=a.e
l=0
case 2:if(!(l<2)){s=4
break}k={}
o=h[l]
k.a=null
q=6
s=9
return A.h(a.j(o),$async$cw)
case 9:q=1
s=8
break
case 6:q=5
g=p.pop()
n=A.e(g)
i=k.a=n
s=8
break
case 5:s=1
break
case 8:if(i!=null)m.push("ada")
new A.cx(k,a).$0()
case 3:++l
s=2
break
case 4:return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cw,r)}`,
  },
  {
    nama: "switchSesudah",
    // switch di dalam fungsi yang sama
    salah: true,
    dart: `
Future<void> switchSesudah(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
  } catch (e) {
    galat = e;
  }
  switch (d.bit) {
    case 0:
      d.lihat('nol');
    case 4:
      d.lihat('empat');
    default:
      if (galat != null) d.lihat('ada');
  }
  d.setState(() => d.lihat(galat));
}`,
    js: `
hP(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j
var $async$cP=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
o=k
l.a=null
q=3
s=6
return A.h(a.j(o),$async$cP)
case 6:q=1
s=5
break
case 3:q=2
j=p.pop()
n=A.e(j)
k=l.a=n
s=5
break
case 2:s=1
break
case 5:switch(a.b){case 0:a.e.push("nol")
break
case 4:a.e.push("empat")
break
default:if(k!=null)a.e.push("ada")}new A.cQ(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cP,r)}`,
  },
  {
    nama: "tryBersarang",
    // try di dalam try
    salah: true,
    dart: `
Future<void> tryBersarang(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    try {
      await d.muat(id);
    } catch (e) {
      galat = e;
    }
    if (galat != null) d.lihat('ada');
    await d.muat(id);
  } catch (e) {
    d.lihat('luar');
  }
  d.setState(() => d.lihat(galat));
}`,
    js: `
hW(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j,i
var $async$bd=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
o=k
l.a=null
q=3
q=7
s=10
return A.h(a.j(o),$async$bd)
case 10:q=3
s=9
break
case 7:q=6
j=p.pop()
n=A.e(j)
k=l.a=n
s=9
break
case 6:s=3
break
case 9:if(k!=null)a.e.push("ada")
s=11
return A.h(a.j(o),$async$bd)
case 11:q=1
s=5
break
case 3:q=2
i=p.pop()
a.e.push("luar")
s=5
break
case 2:s=1
break
case 5:new A.cW(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$bd,r)}`,
  },
  {
    nama: "alir",
    // fungsi async*
    salah: true,
    dart: `
Stream<int> alir(D d) async* {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
    yield 1;
  } catch (e) {
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
h6(a){var $async$b9=A.m(function(b,c){switch(b){case 2:n=q
s=n.pop()
break
case 1:o.push(c)
s=p}for(;;)switch(s){case 0:j={}
i=a.a
i.toString
m=i
j.a=null
p=4
s=7
return A.cc(a.j(m),$async$b9,r)
case 7:s=8
q=[1]
return A.cc(A.eX(1),$async$b9,r)
case 8:p=2
s=6
break
case 4:p=3
h=o.pop()
l=A.e(h)
i=j.a=l
s=6
break
case 3:s=2
break
case 6:if(i!=null)a.e.push("ada")
new A.cl(j,a).$0()
case 1:return A.cc(null,0,r)
case 2:return A.cc(o.at(-1),1,r)}})
var s=0,r=A.fR($async$b9,t.S),q,p=2,o=[],n=[],m,l,k,j,i,h
return A.h0(r)}`,
  },
  {
    nama: "urut",
    // fungsi sync*, try tanpa await
    salah: true,
    dart: `
Iterable<int> urut(D d) sync* {
  final id = d.id!;
  Object? galat;
  try {
    if (d.dua) throw StateError(id);
    yield 1;
  } catch (e) {
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
i_(a){return function(){var s=a
var r=0,q=1,p=[],o,n,m,l,k,j
return function $async$e3(b,c,d){if(c===1){p.push(d)
r=q}for(;;)switch(r){case 0:l={}
k=s.a
k.toString
o=k
l.a=null
q=3
if((s.b&2)!==0){k=A.J(o)
throw A.f(k)}r=6
return b.b=1,1
case 6:q=1
r=5
break
case 3:q=2
j=p.pop()
n=A.e(j)
k=l.a=n
r=5
break
case 2:r=1
break
case 5:if(k!=null)s.e.push("ada")
new A.cZ(l,s).$0()
return 0
case 1:return b.c=p.at(-1),3}}}}`,
  },
  {
    nama: "tanpaAwait",
    // try biasa di fungsi yang tidak async
    salah: true,
    dart: `
void tanpaAwait(D d) {
  final id = d.id!;
  Object? galat;
  try {
    if (d.dua) throw StateError(id);
    d.lihat(id);
  } catch (e) {
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hR(a){var s,r,q,p={},o=a.a
o.toString
s=o
p.a=null
try{if((a.b&2)!==0){o=A.J(s)
throw A.f(o)}a.e.push(A.a(s))}catch(q){r=A.e(q)
o=p.a=r}if(o!=null)a.e.push("ada")
new A.cT(p,a).$0()}`,
  },
  {
    nama: "tandaBool",
    // penanda true dan false
    salah: true,
    dart: `
Future<void> tandaBool(D d) async {
  final id = d.id!;
  var gagal = false;
  try {
    await d.muat(id);
  } catch (_) {
    gagal = true;
  }
  if (gagal) d.lihat('gagal');
  d.setState(() => d.lihat(gagal));
}`,
    js: `
hQ(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k
var $async$cR=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:m={}
l=a.a
l.toString
o=l
m.a=!1
q=3
s=6
return A.h(a.j(o),$async$cR)
case 6:q=1
s=5
break
case 3:q=2
k=p.pop()
m.a=!0
l=!0
s=5
break
case 2:s=1
break
case 5:if(l)a.e.push("gagal")
new A.cS(m,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cR,r)}`,
  },
  {
    nama: "isiBersyarat",
    // diisi hanya kadang-kadang di dalam try, dan catch-nya keluar
    salah: true,
    dart: `
Future<void> isiBersyarat(D d) async {
  final id = d.id!;
  String? nama;
  try {
    if (d.dua) nama = await d.muat(id);
  } catch (e) {
    return d.lihat('tangkap');
  }
  if (nama != null) d.lihat('ada');
  d.setState(() => d.lihat(nama));
}`,
    js: `
hI(a){var s=0,r=A.q(t.H),q,p=2,o=[],n,m,l,k,j,i
var $async$cD=A.m(function(b,c){if(b===1){o.push(c)
s=p}for(;;)switch(s){case 0:k={}
j=a.a
j.toString
n=j
k.a=null
p=4
s=(a.b&2)!==0?7:8
break
case 7:s=9
return A.h(a.j(n),$async$cD)
case 9:m=c
k.a=m
j=m
case 8:p=2
s=6
break
case 4:p=3
i=o.pop()
k=a.e.push("tangkap")
q=k
s=1
break
s=6
break
case 3:s=2
break
case 6:if(j!=null)a.e.push("ada")
new A.cE(k,a).$0()
case 1:return A.o(q,r)
case 2:return A.n(o.at(-1),r)}})
return A.p($async$cD,r)}`,
  },
  {
    nama: "registerTakDikenal",
    // register yang isiannya hilang tidak dideklarasikan sama sekali
    salah: true,
    dart: `
Future<void> registerTakDikenal(D d) async {
  d.lihat(d.id!);
  Object? galat;
  try {
    d.lihat(d.id!);
    await d.muat('x');
  } catch (e) {
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hN(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j
var $async$cK=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
n=a.e
n.push(k)
l.a=null
q=3
n.push(k)
s=6
return A.h(a.j("x"),$async$cK)
case 6:k=t4
q=1
s=5
break
case 3:q=2
j=p.pop()
o=A.e(j)
k=l.a=o
s=5
break
case 2:s=1
break
case 5:if(k!=null)n.push("ada")
new A.cL(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cK,r)}`,
  },
  {
    nama: "denganFinally",
    // ada finally, jadi isinya dibaca ulang
    salah: false,
    dart: `
Future<void> denganFinally(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
  } catch (e) {
    galat = e;
  } finally {
    d.lihat('selesai');
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hx(a){var s=0,r=A.q(t.H),q=1,p=[],o=[],n,m,l,k,j,i
var $async$cs=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:k={}
j=a.a
j.toString
n=j
k.a=null
q=3
s=6
return A.h(a.j(n),$async$cs)
case 6:o.push(5)
s=4
break
case 3:q=2
i=p.pop()
m=A.e(i)
k.a=m
o.push(5)
s=4
break
case 2:o=[1]
case 4:q=1
a.e.push("selesai")
s=o.pop()
break
case 5:if(k.a!=null)a.e.push("ada")
new A.ct(k,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cs,r)}`,
  },
  {
    nama: "isiDiFinally",
    // diisi di finally, yang dilewati semua jalan
    salah: false,
    dart: `
Future<void> isiDiFinally(D d) async {
  final id = d.id!;
  var sibuk = true;
  try {
    await d.muat(id);
  } catch (e) {
    d.lihat('tangkap');
  } finally {
    await null;
    sibuk = false;
  }
  if (sibuk) d.lihat('sibuk');
  d.setState(() => d.lihat(sibuk));
}`,
    js: `
hJ(a){var s=0,r=A.q(t.H),q=1,p=[],o=[],n,m,l,k,j
var $async$bc=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
n=k
l.a=!0
q=3
s=6
return A.h(a.j(n),$async$bc)
case 6:o.push(5)
s=4
break
case 3:q=2
j=p.pop()
a.e.push("tangkap")
o.push(5)
s=4
break
case 2:o=[1]
case 4:q=1
k=A.bP(null,t.P)
s=7
return A.h(k,$async$bc)
case 7:k=l.a=!1
s=o.pop()
break
case 5:if(k)a.e.push("sibuk")
new A.cF(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$bc,r)}`,
  },
  {
    nama: "suksesMenulisNull",
    // jalur sukses menulis null, dan hanya jalur itu
    salah: false,
    dart: `
Future<void> suksesMenulisNull(D d) async {
  final id = d.id!;
  Object? galat = 'awal';
  try {
    await d.muat(id);
    galat = null;
  } catch (e) {
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.setState(() => d.lihat(galat));
}`,
    js: `
hO(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j
var $async$cN=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
o=k
k=l.a="awal"
q=3
s=6
return A.h(a.j(o),$async$cN)
case 6:k=l.a=null
q=1
s=5
break
case 3:q=2
j=p.pop()
n=A.e(j)
k=l.a=n
s=5
break
case 2:s=1
break
case 5:if(k!=null)a.e.push("ada")
new A.cO(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cN,r)}`,
  },
  {
    nama: "duaJalurDiisi",
    // dua jalur mengisi nilai yang bukan konstanta
    salah: false,
    dart: `
Future<void> duaJalurDiisi(D d) async {
  final id = d.id!;
  Object? hasil;
  try {
    hasil = await d.muat(id);
  } catch (e) {
    hasil = 'cadangan $e';
  }
  if (hasil != null) d.lihat('ada');
  d.setState(() => d.lihat(hasil));
}`,
    js: `
hA(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j,i
var $async$cy=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
o=k
l.a=null
q=3
i=l
s=6
return A.h(a.j(o),$async$cy)
case 6:i.a=c
q=1
s=5
break
case 3:q=2
j=p.pop()
n=A.e(j)
l.a="cadangan "+A.a(n)
s=5
break
case 2:s=1
break
case 5:a.e.push("ada")
new A.cz(l,a).$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cy,r)}`,
  },
  {
    nama: "tanpaClosure",
    // variabelnya tidak dipakai closure
    salah: false,
    dart: `
Future<void> tanpaClosure(D d) async {
  final id = d.id!;
  Object? galat;
  try {
    await d.muat(id);
  } catch (e) {
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.lihat(galat);
}`,
    js: `
hS(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j
var $async$cU=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:k=a.a
k.toString
o=k
n=null
q=3
s=6
return A.h(a.j(o),$async$cU)
case 6:q=1
s=5
break
case 3:q=2
j=p.pop()
m=A.e(j)
n=m
s=5
break
case 2:s=1
break
case 5:if(n!=null)a.e.push("ada")
a.e.push(A.a(n))
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cU,r)}`,
  },
  {
    nama: "closureLebihDulu",
    // closure dibuat sebelum try
    salah: false,
    dart: `
Future<void> closureLebihDulu(D d) async {
  final id = d.id!;
  Object? galat;
  void lapor() => d.lihat(galat);
  d.setState(lapor);
  try {
    await d.muat(id);
  } catch (e) {
    galat = e;
  }
  if (galat != null) d.lihat('ada');
  d.setState(lapor);
}`,
    js: `
hu(a){var s=0,r=A.q(t.H),q=1,p=[],o,n,m,l,k,j
var $async$cp=A.m(function(b,c){if(b===1){p.push(c)
s=q}for(;;)switch(s){case 0:l={}
k=a.a
k.toString
o=k
l.a=null
k=new A.cq(l,a)
k.$0()
q=3
s=6
return A.h(a.j(o),$async$cp)
case 6:q=1
s=5
break
case 3:q=2
j=p.pop()
n=A.e(j)
l.a=n
s=5
break
case 2:s=1
break
case 5:if(l.a!=null)a.e.push("ada")
k.$0()
return A.o(null,r)
case 1:return A.n(p.at(-1),r)}})
return A.p($async$cp,r)}`,
  },
];
