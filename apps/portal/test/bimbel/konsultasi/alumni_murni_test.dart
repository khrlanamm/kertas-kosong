import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_alumni.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_konsultasi.dart' show seminarKonsultasi, seminarKonsultasiMenunggu;
import 'package:portal/data/model.dart' show JenisProgram, Pendaftar, Pengguna, Peran, StatusPendaftar;
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/tulis_alumni.dart';
import 'package:portal/util/bimbel/saring_alumni.dart';
import 'package:portal/util/bimbel/tautan_wa.dart';
import 'package:portal/util/saring.dart' show normalCari;

import '../bantu/tulis_alumni_palsu.dart';

Alumni orang(
  String id,
  String nama, {
  String kampus = 'Universitas Gadjah Mada',
  String fakultas = 'Fakultas Teknik',
  String jurusan = 'Teknik Sipil',
  String prodi = '',
  String label = '',
  bool konselor = false,
  String? foto,
}) => Alumni(
  id: id,
  isi: IsiAlumni(
    nama: nama,
    kampus: kampus,
    fakultas: fakultas,
    jurusan: jurusan,
    prodi: prodi,
    noWa: '081234567890',
    label: label,
    konselor: konselor,
  ),
  fotoPath: foto == null ? null : 'alumni/$id/$foto',
  fotoUrl: foto == null ? null : 'https://firebasestorage.googleapis.com/v0/b/uji/o/alumni%2F$id%2F$foto?alt=media',
);

Future<HasilSimpanAlumni> _simpan(
  TulisAlumni tulis, {
  required String uid,
  required IsiAlumni isi,
  required PilihanFotoAlumni foto,
  Alumni? lama,
  void Function()? tertunda,
}) => simpanAlumni(tulis, uid: uid, isi: isi, foto: foto, lama: lama, tertunda: tertunda ?? () => fail('tidak tertunda'), disampaikan: () => true);

void main() {
  group('model Alumni', () {
    test('dariMap membaca semua kolom dan lunak terhadap data rusak', () {
      final a = Alumni.dariMap('a1', {
        'nama': 'Rina Kartika',
        'kampus': 'UGM',
        'fakultas': 'Teknik',
        'jurusan': 'Teknik Sipil',
        'prodi': 'Sipil',
        'noWa': '081234567890',
        'label': 'Alumni 2024',
        'konselor': true,
        'fotoPath': 'alumni/a1/foto-1.jpg',
        'fotoUrl': 'https://contoh.id/f.jpg',
        'setuju': Timestamp.fromMillisecondsSinceEpoch(1764813600000),
        'setujuOleh': 'uid-admin',
      });
      expect(a.nama, 'Rina Kartika');
      expect(a.konselor, isTrue);
      expect(a.berfoto, isTrue);
      expect(a.setuju, DateTime.fromMillisecondsSinceEpoch(1764813600000));
      expect(a.setujuOleh, 'uid-admin');
      final rusak = Alumni.dariMap('a2', {'nama': 3, 'konselor': 'ya', 'fotoPath': '', 'fotoUrl': null});
      expect(rusak.nama, '');
      expect(rusak.konselor, isFalse);
      expect(rusak.berfoto, isFalse);
      expect(Alumni.dariMap('a3', null).isi, const IsiAlumni());
    });

    test('urutAlumni mengurutkan nama tanpa membedakan huruf besar-kecil, lalu id', () {
      final hasil = urutAlumni([orang('b', 'budi'), orang('a2', 'Andi'), orang('a1', 'andi'), orang('c', 'Citra')]);
      expect(hasil.map((a) => a.id), ['a1', 'a2', 'b', 'c']);
    });

    test('ProgramBimbel.konsultasi dibaca dari dokumen, dikirim keMap, dan terbuka untuk bimbel dan seminar (A-179)', () {
      final bimbel = ProgramBimbel.dariMap('p', {'jenis': 'bimbel', 'konsultasi': true});
      expect(bimbel.konsultasi, isTrue);
      expect(bimbel.konsultasiTerbuka, isTrue);
      expect(bimbel.keMap()['konsultasi'], isTrue);
      expect(ProgramBimbel.dariMap('p', {'jenis': 'bimbel'}).konsultasiTerbuka, isFalse);
      expect(ProgramBimbel.dariMap('s', {'jenis': 'seminar', 'konsultasi': true}).konsultasiTerbuka, isTrue);
      expect(ProgramBimbel.dariMap('s', {'jenis': 'seminar'}).konsultasiTerbuka, isFalse);
      expect(Kontrak.daftarKunciPerubahanProgram, contains('konsultasi'));
    });

    test('keterangan Aktifkan Konsultasi Jurusan menyebut siapa yang melihat dan semua kontaknya (A-204)', () {
      for (final (bimbel, siapa) in [(true, 'Anggota yang diterima'), (false, 'Peserta seminar yang diterima')]) {
        final teks = teksKonsultasiProgram(bimbel: bimbel);
        expect(teks, startsWith(siapa));
        for (final kontak in ['WhatsApp', 'email', 'Instagram', 'TikTok']) {
          expect(teks, contains(kontak), reason: siapa);
        }
      }
    });
  });

  group('saringan alumni', () {
    final semua = urutAlumni([
      orang('k1', 'Rina Kartika', jurusan: 'Teknik Sipil', konselor: true, label: 'Alumni Bimbel Ayo Kuliah 2024'),
      orang('k2', 'Dewi Lestari', kampus: 'Universitas Indonesia', fakultas: 'Fakultas Kedokteran', jurusan: 'Kedokteran', konselor: true),
      orang('a1', 'Budi Santoso', kampus: 'universitas gadjah  mada', jurusan: 'teknik sipil', prodi: 'Teknik Sipil'),
      orang('a2', 'Andi Pratama', kampus: 'Institut Teknologi Bandung', fakultas: 'STEI', jurusan: 'Informatika'),
      orang('a3', 'Sari Wulan', kampus: 'Universitas Indonesia', fakultas: 'Fakultas Hukum', jurusan: 'Ilmu Hukum'),
    ]);

    test('cari mencocokkan setiap kata di nama, kampus, fakultas, jurusan, prodi, atau label', () {
      expect(cocokCariAlumni(semua.firstWhere((a) => a.id == 'k1'), '  ayo   KULIAH '), isTrue);
      expect(cocokCariAlumni(semua.firstWhere((a) => a.id == 'a2'), 'informatika bandung'), isTrue);
      expect(cocokCariAlumni(semua.firstWhere((a) => a.id == 'a2'), 'informatika hukum'), isFalse);
      expect(cocokCariAlumni(semua.first, ''), isTrue);
    });

    test('singkatan kampus menemukan nama lengkapnya, dan nama lengkap menemukan yang ditulis singkatan (A-204)', () {
      bool cocok(String kampus, String kueri) => cocokCariAlumni(orang('x', 'Rina', kampus: kampus), kueri);
      expect(cocok('Institut Teknologi Bandung', 'ITB'), isTrue);
      expect(cocok('Institut Teknologi Bandung', 'itb sipil'), isTrue);
      expect(cocok('Universitas Airlangga', 'unair'), isTrue);
      expect(cocok('Universitas Pembangunan Nasional \u201cVeteran\u201d Jawa Timur', 'upn'), isTrue);
      // Singkatan bukan huruf awal tiap kata: UNS milik Sebelas Maret, UNESA milik Negeri Surabaya.
      expect(cocok('Universitas Sebelas Maret', 'uns'), isTrue);
      expect(cocok('Universitas Negeri Surabaya', 'uns'), isFalse);
      expect(cocok('Universitas Negeri Surabaya', 'unesa'), isTrue);
      expect(cocok('Universitas Sebelas Maret', 'unesa'), isFalse);
      expect(cocok('ITS', 'sepuluh nopember'), isTrue);
      expect(cocok('Universitas Contoh', 'itb'), isFalse);
      expect([for (final k in singkatanKampus.keys) if (k != normalCari(k)) k], isEmpty, reason: 'kunci yang tidak ternormalisasi tidak pernah cocok');
      // Pilihan di filter Kampus tetap memakai nama yang tertulis di kartu.
      expect(pilihanKampus([orang('x', 'Rina', kampus: 'ITS')]), ['ITS']);
    });

    test('cari alumni memakai aturan pencarian daftar lain: petik dan aksen diabaikan, angka pendek berdiri sendiri (A-204)', () {
      final a = orang('x', "Nur'aini José", label: 'Alumni Bimbel Ayo Kuliah 2024');
      expect(cocokCariAlumni(a, 'nuraini'), isTrue);
      expect(cocokCariAlumni(a, 'nur\u2019aini jose'), isTrue);
      expect(cocokCariAlumni(a, '2024'), isTrue);
      expect(cocokCariAlumni(a, '24'), isFalse);
    });

    test('pilihan kampus dan jurusan unik tanpa membedakan huruf besar-kecil, ejaan terbanyak lalu berhuruf kapital', () {
      expect(pilihanKampus(semua), ['Institut Teknologi Bandung', 'Universitas Gadjah Mada', 'Universitas Indonesia']);
      expect(pilihanJurusan(semua), ['Ilmu Hukum', 'Informatika', 'Kedokteran', 'Teknik Sipil']);
      expect(pilihanJurusan(semua, kampus: 'UNIVERSITAS INDONESIA'), ['Ilmu Hukum', 'Kedokteran']);
      expect(pilihanUnik(['', '  ']), isEmpty);
    });

    test('bagiAlumni memisahkan konselor (atas) dari alumni (bawah) tanpa mengulang konselor', () {
      final b = bagiAlumni(semua, const SaringanAlumni());
      expect(b.konselor.map((a) => a.id), ['k2', 'k1']);
      expect(b.alumni.map((a) => a.id), ['a2', 'a1', 'a3']);
      expect(b.kosong, isFalse);
    });

    test('saringan kampus, jurusan, dan cari berlaku pada kedua bagian', () {
      final ugmSipil = bagiAlumni(semua, const SaringanAlumni(kampus: 'Universitas Gadjah Mada', jurusan: 'Teknik Sipil'));
      expect(ugmSipil.konselor.map((a) => a.id), ['k1']);
      expect(ugmSipil.alumni.map((a) => a.id), ['a1']);
      final ui = bagiAlumni(semua, const SaringanAlumni(kampus: 'Universitas Indonesia', kueri: 'hukum'));
      expect(ui.konselor, isEmpty);
      expect(ui.alumni.map((a) => a.id), ['a3']);
      expect(bagiAlumni(semua, const SaringanAlumni(kueri: 'tidak ada')).kosong, isTrue);
      expect(const SaringanAlumni().aktif, isFalse);
      expect(const SaringanAlumni(kueri: '  ').aktif, isFalse);
      expect(const SaringanAlumni(jurusan: 'Kedokteran').aktif, isTrue);
    });
  });

  group('kontak lain (A-180)', () {
    test('normalisasi email, TikTok, dan tautan profil', () {
      expect(normalEmailAlumni('  Rina@Contoh.ID '), 'rina@contoh.id');
      expect(normalEmailAlumni('rina@contoh'), isNull);
      expect(normalEmailAlumni('rina @contoh.id'), isNull);
      expect(normalTiktokAlumni('@RinaK'), 'rinak');
      expect(normalTiktokAlumni('https://www.tiktok.com/@rina.k?lang=id'), 'rina.k');
      expect(normalTiktokAlumni('r'), isNull);
      expect(tautanInstagram('@Rina.K').toString(), 'https://www.instagram.com/rina.k/');
      expect(tautanTiktok('rinak').toString(), 'https://www.tiktok.com/@rinak');
      expect(tautanEmail('rina@contoh.id', subjek: 'Halo', pesan: 'a b').toString(), 'mailto:rina@contoh.id?subject=Halo&body=a%20b');
      expect(tautanEmail(''), isNull);
      expect(tautanInstagram(''), isNull);
      expect(tautanTiktok(''), isNull);
    });

    test('pola normalisasi selaras dengan kontrak', () {
      for (final e in ['rina@contoh.id', 'a.b+c@kampus.ac.id']) {
        expect(RegExp(Kontrak.polaKontakEmailAlumni).hasMatch(normalEmailAlumni(e)!), isTrue, reason: e);
      }
      expect(RegExp(Kontrak.polaKontakTiktokAlumni).hasMatch(normalTiktokAlumni('@Rina.K_24')!), isTrue);
      expect(RegExp(Kontrak.polaKontakEmailAlumni).hasMatch(''), isTrue);
    });

    test('adaKontak dan dariMap dokumen lama tanpa kolom kontak baru', () {
      final lama = Alumni.dariMap('x', {'nama': 'Lama', 'noWa': ''});
      expect(lama.email, '');
      expect(lama.instagram, '');
      expect(lama.tiktok, '');
      expect(lama.isi.adaKontak, isFalse);
      expect(const IsiAlumni(tiktok: 'rinak').adaKontak, isTrue);
    });
  });

  group('tautan WhatsApp', () {
    test('nomor 08, +62, dan 62 menjadi wa.me/62...; nomor tidak sah menghasilkan null', () {
      expect(tautanWa('081234567890').toString(), 'https://wa.me/6281234567890');
      expect(tautanWa('+62 812-3456-7890').toString(), 'https://wa.me/6281234567890');
      expect(tautanWa('6281234567890').toString(), 'https://wa.me/6281234567890');
      expect(tautanWa('12345'), isNull);
    });

    test('pesan di-encode dengan %20, dan terbaca utuh kembali', () {
      final u = tautanWa('081234567890', pesan: 'Halo Kak Rina, saya Budi & teman?')!;
      expect(u.toString(), startsWith('https://wa.me/6281234567890?text=Halo%20Kak%20Rina%2C%20saya%20Budi%20%26%20teman%3F'));
      expect(u.queryParameters['text'], 'Halo Kak Rina, saya Budi & teman?');
    });

    test('pesan pembuka memakai nama depan, peran, program, jurusan, dan kampus; bagian kosong dilewati', () {
      expect(
        pesanPembukaWa(
          namaAlumni: 'Rina Kartika',
          namaSaya: 'Budi Santoso',
          peran: 'peserta',
          judulProgram: 'Bimbel UTBK 2027',
          jurusan: 'Teknik Sipil',
          kampus: 'Universitas Gadjah Mada',
        ),
        'Halo Kak Rina, saya Budi, peserta Bimbel UTBK 2027. Saya ingin bertanya tentang jurusan Teknik Sipil di Universitas Gadjah Mada.',
      );
      expect(
        pesanPembukaWa(namaAlumni: '', namaSaya: '', peran: '', judulProgram: '', jurusan: 'Kedokteran', kampus: ''),
        'Halo Kak. Saya ingin bertanya tentang jurusan Kedokteran.',
      );
    });

    test('nama sapaan melewati gelar dan singkatan di depan nama (A-204)', () {
      for (final (nama, sapaan) in [
        ('  Siti   Aminah ', 'Siti'),
        ('Dr. Maya Konselor', 'Maya'),
        ('dr Budi', 'Budi'),
        ('Prof. Dr. Ir. Bambang Wijaya', 'Bambang'),
        ('H. Ahmad, S.Pd.', 'Ahmad'),
        ('Budi, S.Pd.', 'Budi'),
        ('M. Rizky', 'Rizky'),
        ('M.Rizky Pratama', 'Rizky'),
        ('Moh Ali', 'Ali'),
        ('I Made Wirawan', 'Made'),
        // Gelar yang menempel di belakang koma bukan bagian namanya.
        ('Budi,S.Pd', 'Budi'),
        ('Budi,S.Pd.', 'Budi'),
        ('Dr. Andi,M.Kom', 'Andi'),
        ('Dr.Andi,M.Kom', 'Andi'),
        ('Rina Wati,S.Si', 'Rina'),
        ('drg Maya Sari', 'Maya'),
        ('drh. Tono', 'Tono'),
        ('drh Tono', 'Tono'),
        // Tidak ada kata lain: namanya dipakai utuh.
        ('Dr.', 'Dr.'),
        ('A. B.', 'A. B.'),
        ('', ''),
      ]) {
        expect(namaDepan(nama), sapaan, reason: nama);
      }
      expect(
        pesanPembukaWa(namaAlumni: 'Dr. Maya Konselor', namaSaya: 'M. Rizky', peran: 'peserta', judulProgram: 'Bimbel UTBK 2027', jurusan: 'Kedokteran', kampus: ''),
        'Halo Kak Maya, saya Rizky, peserta Bimbel UTBK 2027. Saya ingin bertanya tentang jurusan Kedokteran.',
      );
    });
  });

  group('payload dan alur simpan alumni', () {
    const isi = IsiAlumni(nama: 'Rina', kampus: 'UGM', jurusan: 'Teknik Sipil', noWa: '081234567890', konselor: true);
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);

    test('payload buat memuat tepat semua kunci dokumen; ubah tanpa setuju, setujuOleh, dan dibuat, dan foto hanya bila diganti', () {
      final buat = PayloadAlumni.buat(isi: isi, uid: 'uid-admin');
      expect(buat.keys.toSet(), kunciDokumenAlumni.toSet());
      expect(buat['setuju'], isA<FieldValue>());
      expect(buat['setujuOleh'], 'uid-admin');
      expect(buat['fotoPath'], isNull);
      final kunciUbah = kunciDokumenAlumni.toSet().difference({'setuju', 'setujuOleh', 'dibuat'});
      final diganti = PayloadAlumni.ubah(
        isi: isi,
        uid: 'uid-admin',
        gantiFoto: true,
        foto: const FotoAlumni(path: 'alumni/a/f.jpg', url: 'https://x.id/f'),
      );
      expect(diganti.keys.toSet(), kunciUbah);
      expect(diganti['fotoPath'], 'alumni/a/f.jpg');
      final dihapus = PayloadAlumni.ubah(isi: isi, uid: 'uid-admin', gantiFoto: true);
      expect(dihapus.keys.toSet(), kunciUbah);
      expect((dihapus['fotoPath'], dihapus['fotoUrl']), (null, null));
      expect(PayloadAlumni.ubah(isi: isi, uid: 'uid-admin', gantiFoto: false).keys.toSet(), kunciUbah.difference({'fotoPath', 'fotoUrl'}));
    });

    test('jalur foto memakai id, waktu, dan ekstensi sesuai jenis', () {
      expect(jalurFotoAlumni('a1', 5, 'image/jpeg'), 'alumni/a1/foto-5.jpg');
      expect(jalurFotoAlumni('a1', 5, 'image/png'), 'alumni/a1/foto-5.png');
      expect(jalurFotoAlumni('a1', 5, 'image/webp'), 'alumni/a1/foto-5.webp');
      expect(RegExp(Kontrak.polaBerkasFotoAlumni).hasMatch(jalurFotoAlumni('a1', 1764813600000, 'image/jpeg').split('/').last), isTrue);
    });

    test('tambah dengan foto: unggah dulu, lalu buat dokumen', () async {
      final t = TulisAlumniPalsu();
      final h = await _simpan(t, uid: 'uid-admin', isi: isi, foto: FotoBaru(jpeg));
      expect(h.peringatan, isNull);
      expect(t.log, ['unggahFoto:${h.id}', 'buat:${h.id}']);
      expect(t.data[h.id]!.berfoto, isTrue);
    });

    test('ganti foto: unggah baru, ubah dokumen, lalu hapus berkas lama', () async {
      final lama = orang('a1', 'Rina', foto: 'foto-lama.jpg');
      final t = TulisAlumniPalsu(awal: [lama])..berkas.add(lama.fotoPath!);
      final h = await _simpan(t, uid: 'uid-admin', isi: isi, foto: FotoBaru(jpeg), lama: lama);
      expect(t.log, ['unggahFoto:a1', 'ubah:a1', 'hapusFoto:alumni/a1/foto-lama.jpg']);
      expect(h.peringatan, isNull);
      expect(t.data['a1']!.fotoPath, isNot(lama.fotoPath));
    });

    test('foto tetap: tidak ada unggah dan tidak ada hapus berkas', () async {
      final lama = orang('a1', 'Rina', foto: 'f.jpg');
      final t = TulisAlumniPalsu(awal: [lama]);
      await _simpan(t, uid: 'uid-admin', isi: isi, foto: const FotoTetap(), lama: lama);
      expect(t.log, ['ubah:a1']);
      expect(t.data['a1']!.fotoPath, lama.fotoPath);
    });

    test('foto tetap: foto yang baru diganti admin lain tidak dikembalikan ke foto lama (A-204)', () async {
      final dibuka = orang('a1', 'Rina', foto: 'lama.jpg');
      final t = TulisAlumniPalsu(awal: [orang('a1', 'Rina', foto: 'baru.jpg')]);
      await _simpan(t, uid: 'uid-admin', isi: isi, foto: const FotoTetap(), lama: dibuka);
      expect(t.data['a1']!.fotoPath, 'alumni/a1/baru.jpg');
      expect(t.data['a1']!.kampus, 'UGM');
    });

    test('foto dihapus: dokumen tanpa foto, lalu berkas lama dihapus; gagal hapus berkas hanya peringatan', () async {
      final lama = orang('a1', 'Rina', foto: 'f.jpg');
      final t = TulisAlumniPalsu(awal: [lama])..galat['hapusFoto'] = const GalatBimbel(kode: 'unavailable', pesan: 'x');
      final h = await _simpan(t, uid: 'uid-admin', isi: isi, foto: const FotoDihapus(), lama: lama);
      expect(t.log, ['ubah:a1', 'hapusFoto:alumni/a1/f.jpg']);
      expect(t.data['a1']!.berfoto, isFalse);
      expect(h.peringatan, pesanFotoLamaTertinggal);
    });

    test('tulis dokumen gagal: berkas yang baru diunggah dibersihkan dan galat diteruskan', () async {
      final t = TulisAlumniPalsu()..galat['buat'] = const GalatBimbel(kode: 'permission-denied', pesan: 'Ditolak.');
      await expectLater(_simpan(t, uid: 'uid-admin', isi: isi, foto: FotoBaru(jpeg)), throwsA(isA<GalatBimbel>()));
      expect(t.log, ['unggahFoto:alumniBaru1', 'buat:alumniBaru1', 'hapusFoto:alumni/alumniBaru1/foto-1.jpg']);
      expect(t.berkas, isEmpty);
    });

    test('tulisan tertunda: berkas barunya tetap ada, lalu dibersihkan hanya bila akhirnya ditolak (A-227)', () async {
      for (final ditolak in [false, true]) {
        final server = Completer<void>();
        final t = TulisAlumniPalsu()..galat['buat'] = GalatTertunda(server.future);
        final tertunda = <String>[];
        final hasil = _simpan(t, uid: 'uid-admin', isi: isi, foto: FotoBaru(jpeg), tertunda: () => tertunda.add('tertunda'));
        await pumpEventQueue();
        expect(tertunda, ['tertunda']);
        expect(t.berkas, hasLength(1), reason: 'dokumen yang terkirim nanti menunjuk ke berkas ini');
        if (ditolak) {
          server.completeError(const GalatBimbel(kode: 'permission-denied', pesan: 'Ditolak.'));
          await expectLater(hasil, throwsA(isA<GalatBimbel>().having((g) => g.kode, 'kode', 'permission-denied')));
          expect(t.berkas, isEmpty);
        } else {
          server.complete();
          expect((await hasil).id, 'alumniBaru1');
          expect(t.berkas, hasLength(1));
        }
      }
    });

    test('mengganti foto yang tulisannya tertunda: berkas lama dibersihkan sesudah tersimpan, atau berkas barunya bila ditolak (A-204)', () async {
      for (final ditolak in [false, true]) {
        final server = Completer<void>();
        final lama = orang('a1', 'Rina', foto: 'lama.jpg');
        final t = TulisAlumniPalsu(awal: [lama])
          ..berkas.add(lama.fotoPath!)
          ..galat['ubah'] = GalatTertunda(server.future);
        final hasil = _simpan(t, uid: 'uid-admin', isi: isi, foto: FotoBaru(jpeg), lama: lama, tertunda: () {});
        await pumpEventQueue();
        expect(t.berkas, {'alumni/a1/lama.jpg', 'alumni/a1/foto-1.jpg'});
        if (ditolak) {
          server.completeError(const GalatBimbel(kode: 'permission-denied', pesan: 'Ditolak.'));
          await expectLater(hasil, throwsA(isA<GalatBimbel>()));
          expect(t.berkas, {'alumni/a1/lama.jpg'});
        } else {
          server.complete();
          await hasil;
          expect(t.berkas, {'alumni/a1/foto-1.jpg'});
        }
      }
    });

    test('hapus alumni: berkas foto lalu dokumen; foto yang belum bisa dihapus membiarkan datanya (r8-31)', () async {
      final a = orang('a1', 'Rina', foto: 'f.jpg');
      final t = TulisAlumniPalsu(awal: [a]);
      await hapusAlumni(t, a);
      expect(t.log, ['hapusFoto:alumni/a1/f.jpg', 'hapus:a1']);
      final t2 = TulisAlumniPalsu(awal: [a])..galat['hapusFoto'] = Exception('x');
      await expectLater(
        hapusAlumni(t2, a),
        throwsA(isA<GalatBimbel>().having((g) => g.pesan, 'pesan', 'Penghapusan foto belum selesai. Periksa koneksi, lalu tekan Hapus lagi.')),
      );
      expect(t2.log, ['hapusFoto:alumni/a1/f.jpg']);
      final tanpaFoto = TulisAlumniPalsu(awal: [orang('a2', 'Budi')]);
      await hapusAlumni(tanpaFoto, orang('a2', 'Budi'));
      expect(tanpaFoto.log, ['hapus:a2']);
    });
  });

  group('seminarKonsultasi (A-179)', () {
    const data = Pengguna(uid: 'u', nama: 'Rani', email: 'r@contoh.id', peran: Peran.siswa);
    Pendaftar daftar(String pid, StatusPendaftar status) => Pendaftar(uid: 'u', programId: pid, email: 'r@contoh.id', status: status, data: data);
    ProgramBimbel program(String id, {JenisProgram jenis = JenisProgram.seminar, bool konsultasi = true, int tahun = 2026}) =>
        ProgramBimbel(id: id, jenis: jenis, konsultasi: konsultasi, status: StatusProgram.terbit, dibuat: DateTime.utc(tahun));

    test('seminar diterima yang mencentang konsultasi; yang dibuat terakhir bila lebih dari satu', () {
      final semua = [program('s1', tahun: 2025), program('s2', tahun: 2027), program('s3', tahun: 2026)];
      final milik = [for (final id in ['s1', 's2', 's3']) daftar(id, StatusPendaftar.diterima)];
      expect(seminarKonsultasi(semua, milik)?.id, 's2');
    });

    test('menunggu, ditolak, seminar tanpa konsultasi, program bimbel, dan program yang tidak dimuat dilewati', () {
      final semua = [
        program('menunggu'),
        program('ditolak'),
        program('tutup', konsultasi: false),
        program('bimbel', jenis: JenisProgram.bimbel),
      ];
      final milik = [
        daftar('menunggu', StatusPendaftar.menunggu),
        daftar('ditolak', StatusPendaftar.ditolak),
        daftar('tutup', StatusPendaftar.diterima),
        daftar('bimbel', StatusPendaftar.diterima),
        daftar('hilang', StatusPendaftar.diterima),
      ];
      expect(seminarKonsultasi(semua, milik), isNull);
      expect(seminarKonsultasi(const [], const []), isNull);
    });

    test('seminarKonsultasiMenunggu: hanya seminar terbit yang mencentangnya dan pendaftarannya belum diputuskan (A-200)', () {
      final semua = [
        program('lama', tahun: 2025),
        program('baru', tahun: 2027),
        program('diterima', tahun: 2028),
        program('tutup', konsultasi: false, tahun: 2028),
        program('bimbel', jenis: JenisProgram.bimbel, tahun: 2028),
        ProgramBimbel(id: 'selesai', jenis: JenisProgram.seminar, konsultasi: true, status: StatusProgram.selesai, dibuat: DateTime.utc(2028)),
      ];
      final milik = [
        for (final id in ['lama', 'baru', 'tutup', 'bimbel', 'selesai']) daftar(id, StatusPendaftar.menunggu),
        daftar('diterima', StatusPendaftar.diterima),
      ];
      expect(seminarKonsultasiMenunggu(semua, milik)?.id, 'baru');
      expect(seminarKonsultasiMenunggu(semua, [daftar('selesai', StatusPendaftar.menunggu)]), isNull);
    });
  });
}
