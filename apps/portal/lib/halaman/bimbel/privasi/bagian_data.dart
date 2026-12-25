import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_kabar.dart' show IsianKabar;
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/model_sertifikat.dart';
import '../../../data/model.dart';
import '../../../tema.dart';
import '../../../util/bimbel/penempatan.dart' show teksPilihanMapel;
import '../../../util/bimbel/peringkat.dart';
import '../../../util/bimbel/kabar.dart' show ukuranBerkasTeks;
import '../../../util/bimbel/sertifikat.dart' show formatKodeSertifikat, tanggalTerbitPanjang;
import '../../../util/waktu.dart';
import '../../../widget/bimbel/berkas_pendaftaran.dart';
import '../../../widget/ringkasan_profil.dart';

// Tampilan murni tiap bagian "Data saya": menerima data yang sudah dimuat dan menampilkannya apa adanya dalam bahasa awam.
// Tanpa provider dan tanpa jaringan, jadi mudah diuji. Teks sekunder memakai warna yang kontrasnya lolos AA di atas putih.

/// Pengganti judul program yang tidak terbaca anggota: masih draf atau sedang dihapus.
const String teksTanpaNamaProgram = 'Nama program tidak tersedia';

String _ya(bool v) => v ? 'Ya' : 'Tidak';

/// Nama mapel dari id menurut [program]; id apa adanya bila program tidak terbaca.
String namaMapel(String id, ProgramBimbel? program) {
  for (final m in program?.mapel ?? const <Mapel>[]) {
    if (m.id == id) return m.nama.isEmpty ? id : m.nama;
  }
  return id;
}

/// Label pertemuan dari id `{kelas}_{mapel}_{fase}`, mis. "Penalaran Umum, fase 1 (kelas A)".
String labelPertemuan(String id, ProgramBimbel? program) {
  final bagian = id.split('_');
  if (bagian.length < 3) return id;
  return '${namaMapel(bagian[1], program)}, fase ${bagian[2]} (kelas ${bagian[0]})';
}

/// Satu pasang label dan nilai. Nilai kosong tampil "Tidak diisi" (teks, bukan hanya warna).
class BarisData extends StatelessWidget {
  const BarisData(this.label, this.nilai, {super.key, this.tampilBilaKosong = true});

  final String label;
  final String nilai;

  /// False menyembunyikan baris bila nilai kosong.
  final bool tampilBilaKosong;

  @override
  Widget build(BuildContext context) {
    final kosong = nilai.trim().isEmpty;
    if (kosong && !tampilBilaKosong) return const SizedBox.shrink();
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: tema.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: Warna.teksRedup)),
            const SizedBox(height: 2),
            Text(kosong ? 'Tidak diisi' : nilai, style: kosong ? const TextStyle(fontStyle: FontStyle.italic, color: Warna.teksRedup) : null),
          ],
        ),
      ),
    );
  }
}

/// Keadaan kosong di dalam kartu.
class PesanKosong extends StatelessWidget {
  const PesanKosong(this.pesan, {super.key});

  final String pesan;

  @override
  Widget build(BuildContext context) => Text(pesan, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup));
}

/// Keadaan memuat di dalam kartu. Sengaja tanpa animasi tak berujung: ikon diam dan teks sudah cukup, dan layar tidak
/// terus "bergerak" bagi pengguna yang mengurangi animasi.
class MemuatBagian extends StatelessWidget {
  const MemuatBagian({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Icon(Icons.hourglass_empty, size: 20, color: Warna.teksRedup),
      const SizedBox(width: Jarak.s3),
      Expanded(child: Text('Memuat...', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup))),
    ],
  );
}

// ---------------------------------------------------------------------------------------------
// Profil

class IsiProfil extends StatelessWidget {
  const IsiProfil(this.p, {super.key});

  final Pengguna? p;

  @override
  Widget build(BuildContext context) {
    final p = this.p;
    if (p == null) return const PesanKosong('Profil belum dibuat. Lengkapi profil dulu supaya datanya tampil di sini.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BarisData('Email', p.email),
        BarisData('Jenis akun', p.peran.label),
        for (final b in barisProfil(p.isiProfil)) BarisData(b.label, b.nilai),
        BarisData('Setuju data disimpan', p.setujuData ? 'Ya' : 'Belum'),
        if (p.setujuWali) const BarisData('Izin orang tua atau wali', 'Ya'),
        BarisData('Versi kebijakan yang disetujui', p.versiPersetujuan, tampilBilaKosong: false),
        BarisData('Disetujui pada', p.setujuPada == null ? '' : formatTanggalJam(p.setujuPada!), tampilBilaKosong: false),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Keanggotaan dan pendaftaran

class IsiKeanggotaan extends StatelessWidget {
  const IsiKeanggotaan({super.key, required this.anggota, this.program});

  final Keanggotaan? anggota;
  final ProgramBimbel? program;

  @override
  Widget build(BuildContext context) {
    final k = anggota;
    if (k == null) return const PesanKosong('Kamu belum bergabung di program bimbel mana pun.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BarisData('Program', program?.judul.isNotEmpty == true ? program!.judul : 'Program tidak bisa dibaca saat ini'),
        BarisData('Peran', k.peran.label),
        BarisData('Status', k.status.label),
        if (k.peran == PeranProgram.peserta) BarisData('Kelas bimbel', k.kelas ?? 'Belum dibagi') else BarisData('Mapel', k.mapel.map((m) => namaMapel(m, program)).join(', '), tampilBilaKosong: false),
        BarisData('Nama di keanggotaan', k.nama),
        BarisData('Bergabung sejak', k.dibuat == null ? '' : formatTanggalSingkat(k.dibuat!), tampilBilaKosong: false),
      ],
    );
  }
}

/// Pendaftaran lengkap: apa yang dikirim, status, dan persetujuan beserta versi dan waktunya.
class IsiPendaftaran extends StatelessWidget {
  const IsiPendaftaran({super.key, required this.pendaftar, this.program, this.tampilJudul = false});

  final PendaftarProgram pendaftar;
  final ProgramBimbel? program;

  /// Tampilkan judul program di atas (untuk daftar pendaftaran di beberapa program).
  final bool tampilJudul;

  Pertanyaan? _pertanyaan(String id) {
    for (final q in program?.aturan(pendaftar.peran).pertanyaan ?? const <Pertanyaan>[]) {
      if (q.id == id) return q;
    }
    return null;
  }

  /// Satu jawaban pertanyaan. Berkas bisa dibuka; panitia mungkin sudah mengubah pertanyaannya, jadi label cadangannya id.
  List<Widget> _jawaban(String id, IsianKabar i) {
    final q = _pertanyaan(id);
    final label = q == null || q.label.isEmpty ? id : q.label;
    final berkas = i.berkas;
    final pilihan = i.pilihan;
    if (berkas != null) {
      return [
        BarisData(label, '${berkas.nama} (${ukuranBerkasTeks(berkas.ukuran)})'),
        Align(
          alignment: Alignment.centerLeft,
          child: TombolBerkasPendaftaran(programId: pendaftar.programId, qid: id, judul: label),
        ),
      ];
    }
    if (pilihan != null) {
      return [BarisData(label, [for (final o in pilihan) q?.opsi.where((x) => x.id == o).firstOrNull?.label ?? o].join(', '))];
    }
    return [BarisData(label, i.teks ?? '')];
  }

  /// Jawaban menurut urutan pertanyaan program; jawaban pertanyaan yang sudah dihapus menyusul.
  List<Widget> _semuaJawaban(Map<String, IsianKabar> isian) {
    final urut = [for (final q in program?.aturan(pendaftar.peran).pertanyaan ?? const <Pertanyaan>[]) if (isian.containsKey(q.id)) q.id];
    final lain = [for (final id in isian.keys) if (!urut.contains(id)) id];
    return [for (final id in [...urut, ...lain]) ..._jawaban(id, isian[id]!)];
  }

  List<Widget> _data(DataPendaftar d) {
    final s = d.setuju;
    return [
      for (final b in barisProfil(d.isiProfil)) BarisData(b.label, b.nilai),
      if (pendaftar.peran.staf) ...[
        BarisData('Pilihan mapel', teksPilihanMapel(d.pilihanMapel, (m) => namaMapel(m, program))),
        BarisData('Pengalaman', d.pengalaman, tampilBilaKosong: false),
        BarisData('Sanggup mengikuti seluruh program', _ya(d.kesanggupan)),
      ],
      if (d.isian.isNotEmpty) ...[const _JudulKecil('Jawabanmu'), ..._semuaJawaban(d.isian)],
      const _JudulKecil('Persetujuan'),
      BarisData('Data pribadi boleh dipakai untuk program', _ya(s.data)),
      if (s.rekaman != null) BarisData('Kelas boleh direkam', _ya(s.rekaman!)),
      if (s.kontrak != null) BarisData('Kontrak belajar', _ya(s.kontrak!)),
      if (s.tampilTim != null) BarisData('Nama boleh tampil di tim pengajar', _ya(s.tampilTim!)),
      if (s.izinOrangTua) const BarisData('Izin orang tua atau wali', 'Ya'),
      BarisData('Versi kebijakan yang disetujui', s.versi),
      BarisData('Disetujui pada', s.pada == null ? '' : formatTanggalJam(s.pada!)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = pendaftar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tampilJudul) BarisData('Program', program?.judul.isNotEmpty == true ? program!.judul : teksTanpaNamaProgram),
        BarisData('Peran', p.peran.label),
        BarisData('Status pendaftaran', p.status.label),
        if (p.peran == PeranProgram.peserta && p.kelas != null) BarisData('Kelas bimbel', p.kelas!),
        BarisData('Dikirim pada', p.dibuat == null ? '' : formatTanggalJam(p.dibuat!), tampilBilaKosong: false),
        BarisData('Diputuskan panitia pada', p.diputuskanPada == null ? '' : formatTanggalJam(p.diputuskanPada!), tampilBilaKosong: false),
        BarisData('Catatan dari panitia', p.catatanAdmin, tampilBilaKosong: false),
        if (p.jenis == JenisProgram.seminar)
          BarisData('Hadir di seminar', p.hadir == null ? 'Belum tercatat' : '${formatTanggalJam(p.hadir!.waktu)} (${p.hadir!.cara.label})'),
        if (p.fotoPath.isNotEmpty)
          BarisData(
            'Foto di pendaftaran',
            // Pendaftaran di program lain tidak punya kartu foto; fotonya ikut terhapus bersama pendaftarannya.
            tampilJudul ? 'Tersimpan di server. Ikut terhapus bila pendaftaran ini dihapus.' : 'Tersimpan (lihat bagian Foto di pendaftaran)',
          ),
        const _JudulKecil('Data pendaftaran'),
        ..._data(p.data),
      ],
    );
  }
}

class _JudulKecil extends StatelessWidget {
  const _JudulKecil(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Jarak.s4, bottom: 2),
    child: Semantics(container: true, header: true, child: Text(teks, style: Theme.of(context).textTheme.titleSmall)),
  );
}

// ---------------------------------------------------------------------------------------------
// Poin, hadir, koreksi, hadiah, abstrak

class IsiPoin extends StatelessWidget {
  const IsiPoin({super.key, required this.skor, required this.posisi, required this.peringkatGagal, this.padaPerbarui});

  final Skor? skor;

  /// Null bila peringkat belum bisa dihitung.
  final PosisiSaya? posisi;
  final bool peringkatGagal;

  /// Membaca ulang daftar skor untuk menghitung peringkat; null menyembunyikan tombol "Perbarui peringkat".
  final VoidCallback? padaPerbarui;

  @override
  Widget build(BuildContext context) {
    final s = skor;
    if (s == null) return const PesanKosong('Belum ada poin. Poin muncul setelah kamu absen, mendapat hadiah, atau panitia memberi koreksi.');
    final pos = posisi;
    final peringkat = peringkatGagal
        ? 'Belum bisa dimuat'
        : pos == null
        ? 'Belum tersedia'
        : (pos.peringkat == null ? 'Belum masuk peringkat' : '${pos.tampil} dari ${pos.total}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BarisData('Total poin', formatAngka(s.poinTampil)),
        BarisData('Peringkat', peringkat),
        if (padaPerbarui != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: padaPerbarui,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Perbarui peringkat'),
            ),
          ),
        BarisData('Nama di papan peringkat', s.nama),
        BarisData('Kelas', s.kelas ?? '', tampilBilaKosong: false),
        BarisData('Kali hadir', '${s.hadir}'),
        BarisData('Hadir di kelas lain', '${s.lintas}'),
        BarisData('Poin bonus', formatAngka(s.bonus)),
        BarisData('Poin abstrak', formatAngka(s.abstrak)),
        BarisData('Poin hadiah', formatAngka(s.hadiah)),
        BarisData('Poin koreksi', formatAngka(s.koreksi)),
      ],
    );
  }
}

class IsiAbsen extends StatelessWidget {
  const IsiAbsen({super.key, required this.daftar, this.program});

  final List<Absen> daftar;
  final ProgramBimbel? program;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Belum ada riwayat hadir.');
    final urut = [...daftar]..sort((a, b) => (b.waktu ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(a.waktu ?? DateTime.fromMillisecondsSinceEpoch(0)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Total ${daftar.length} kali hadir', style: const TextStyle(fontWeight: FontWeight.w600)),
        for (final a in urut)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(labelPertemuan(a.pertemuanId, program), style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    [
                      if (a.waktu != null) formatTanggalSingkat(a.waktu!),
                      a.manual ? 'dicatat manual oleh panitia' : 'lewat kode absen',
                      if (a.lintasKelas) 'di kelas lain',
                      '${formatAngka(a.poin)} poin${a.poinBonus > 0 ? ' (termasuk bonus ${a.poinBonus})' : ''}',
                    ].join(' · '),
                    style: const TextStyle(color: Warna.teksRedup),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class IsiKoreksi extends StatelessWidget {
  const IsiKoreksi({super.key, required this.daftar});

  final List<Koreksi> daftar;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Belum ada koreksi poin.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final k in daftar)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${k.delta >= 0 ? 'Tambah' : 'Kurang'} ${formatAngka(k.delta.abs())} poin', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(k.alasan.isEmpty ? 'Tanpa alasan tertulis' : k.alasan),
                  if (k.waktu != null) Text(formatTanggalSingkat(k.waktu!), style: const TextStyle(color: Warna.teksRedup)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class IsiHadiah extends StatelessWidget {
  const IsiHadiah({super.key, required this.daftar});

  final List<Hadiah> daftar;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Belum ada hadiah poin.');
    final urut = [...daftar]..sort((a, b) => (b.waktu ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(a.waktu ?? DateTime.fromMillisecondsSinceEpoch(0)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final h in urut)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${h.judul.isEmpty ? 'Hadiah poin' : h.judul}: ${formatAngka(h.poin)} poin', style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (h.catatan.isNotEmpty) Text(h.catatan),
                  if (h.waktu != null) Text(formatTanggalSingkat(h.waktu!), style: const TextStyle(color: Warna.teksRedup)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class IsiAbstrak extends StatelessWidget {
  const IsiAbstrak({super.key, required this.daftar, this.program});

  final List<Abstrak> daftar;
  final ProgramBimbel? program;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Belum ada abstrak yang kamu kirim.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in daftar)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(labelPertemuan(a.pertemuanId, program), style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('Status: ${a.status.label}${a.status == StatusAbstrak.diterima ? ' (${formatAngka(a.poin)} poin)' : ''}', style: const TextStyle(color: Warna.teksRedup)),
                  const SizedBox(height: 4),
                  Text(a.teks),
                  if (a.tautan.isNotEmpty) Text('Tautan: ${a.tautan}'),
                  if (a.catatan.isNotEmpty) Text('Catatan peninjau: ${a.catatan}'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Tentor dan fasilitator

/// Nama saya di daftar tim pengajar: satu baris per slot yang memuat [uid]. Nama itu terbaca semua akun portal.
class IsiTimPengajar extends StatelessWidget {
  const IsiTimPengajar({super.key, required this.slot, required this.uid, this.program});

  final List<Slot> slot;
  final String? uid;
  final ProgramBimbel? program;

  Widget _baris(Slot s) {
    final tentor = uid != null && s.tentornya(uid!);
    final saya = (tentor ? s.tentor : s.fasilitator).where((o) => o.uid == uid);
    final nama = saya.isEmpty || saya.first.nama.trim().isEmpty ? 'tanpa nama' : saya.first.nama.trim();
    final peran = tentor ? PeranProgram.tentor : PeranProgram.fasilitator;
    return BarisData('Kelas ${s.kelas}, ${namaMapel(s.mapel, program)}', 'Tampil sebagai "$nama" (${peran.label})');
  }

  @override
  Widget build(BuildContext context) {
    if (slot.isEmpty) return const PesanKosong('Namamu belum ada di daftar tim pengajar mana pun.');
    final urut = [...slot]..sort((a, b) => a.kelas != b.kelas ? a.kelas.compareTo(b.kelas) : a.mapel.compareTo(b.mapel));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final s in urut) _baris(s)]);
  }
}

/// Ringkasan soal bank milik saya: jumlah dan rincian per status. Isi lengkapnya ikut berkas unduhan.
class IsiSoalBank extends StatelessWidget {
  const IsiSoalBank({super.key, required this.daftar});

  final List<SoalBank> daftar;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Kamu belum menulis soal bank.');
    final hitung = {for (final st in StatusBank.values) st: 0};
    for (final s in daftar) {
      hitung[s.status] = (hitung[s.status] ?? 0) + 1;
    }
    final rincian = [
      for (final st in StatusBank.values)
        if ((hitung[st] ?? 0) > 0) '${st.label} ${hitung[st]}',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Total ${daftar.length} soal', style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(rincian, style: const TextStyle(color: Warna.teksRedup)),
        const SizedBox(height: 8),
        const Text('Isi lengkap soalmu ada di halaman Soal saya dan ikut dalam berkas unduhan.', style: TextStyle(color: Warna.teksRedup)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Tryout

class IsiTryout extends StatelessWidget {
  const IsiTryout({super.key, required this.daftar, required this.judul});

  final List<Sesi> daftar;
  final Map<String, String> judul;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Belum ada tryout yang kamu kerjakan.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in daftar)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul[s.ujianId] ?? 'Tryout', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    [
                      s.selesai ? 'Selesai' : 'Belum selesai',
                      '${s.totalBenar} jawaban benar',
                      if (s.skorRata != null) 'skor rata-rata ${formatSkor(s.skorRata!, desimal: 2)}',
                      if (s.uji) 'percobaan admin',
                    ].join(' · '),
                    style: const TextStyle(color: Warna.teksRedup),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Sertifikat

/// Sertifikat milik saya: isi yang tercetak, status, dan kodenya. Tautan berkas tidak ditampilkan (hanya diberikan saat
/// sertifikat dibuka di halaman Sertifikat saya).
class IsiSertifikatSaya extends StatelessWidget {
  const IsiSertifikatSaya({super.key, required this.daftar});

  final List<Sertifikat> daftar;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Belum ada sertifikat atas namamu.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in daftar)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.judulProgram.isEmpty ? 'Sertifikat' : s.judulProgram, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    'Status: ${s.status.label}${s.dicabutPada == null ? '' : ' (${formatTanggal(s.dicabutPada!)})'}',
                    style: const TextStyle(color: Warna.teksRedup),
                  ),
                  const SizedBox(height: 4),
                  Text('Nomor ${s.nomor}, ${s.peranLabel}'),
                  Text('Nama tercetak: ${s.nama}'),
                  if (s.keterangan.isNotEmpty) Text('Keterangan: ${s.keterangan}'),
                  Text('Terbit ${tanggalTerbitPanjang(s.terbit)}, kode ${formatKodeSertifikat(s.kode)}'),
                  if ((s.alasanCabut ?? '').isNotEmpty) Text('Alasan dicabut: ${s.alasanCabut}'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
