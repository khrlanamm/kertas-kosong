import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram;

import '../bantu/fake_fungsi_bimbel.dart';

// Lapisan data syarat media sosial (A-124 sampai A-127): `program.sosmed`, `pendaftar.buktiPath`, dan payload
// `daftarProgram` (bukti, fotoDari) serta `ambilFoto` (jenis).

FakeFungsiBimbel _fake() => FakeFungsiBimbel()
  ..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'})
  ..atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': 'AAAA'});

void main() {
  group('PengaturanSosmed', () {
    test('program tanpa kunci sosmed tidak mewajibkan apa pun dan memakai tautan bawaan', () {
      final p = ProgramBimbel.dariMap('p', {'jenis': 'bimbel', 'judul': 'X'});
      expect(p.sosmed, isNull);
      for (final r in PeranProgram.values) {
        expect(p.sosmedWajib(r), isEmpty, reason: r.nilai);
      }
      expect(p.tautanSosmed(PlatformSosmed.instagram), Kontrak.akunSosmedBawaanInstagram);
      expect(p.tautanSosmed(PlatformSosmed.youtube), Kontrak.akunSosmedBawaanYoutube);
    });

    test('bawaan sama dengan sosmedBawaan server: bimbel semua peran, seminar hanya peserta', () {
      final b = PengaturanSosmed.bawaan(JenisProgram.bimbel).keMap();
      expect(b['akun'], {'instagram': Kontrak.akunSosmedBawaanInstagram, 'youtube': Kontrak.akunSosmedBawaanYoutube});
      expect(b['wajib'], {
        'peserta': ['instagram', 'youtube'],
        'tentor': ['instagram', 'youtube'],
        'fasilitator': ['instagram', 'youtube'],
      });
      expect(PengaturanSosmed.bawaan(JenisProgram.seminar).keMap()['wajib'], {
        'peserta': ['instagram', 'youtube'],
        'tentor': <String>[],
        'fasilitator': <String>[],
      });
    });

    test('dibaca lunak seperti sosmedWajib server: bukan larik kosong, platform asing diabaikan, urutan enum', () {
      final p = ProgramBimbel.dariMap('p', {
        'jenis': 'bimbel',
        'sosmed': {
          'akun': {'instagram': 'https://instagram.com/akun-lain', 'youtube': 'https://evil.example/x'},
          'wajib': {
            'peserta': ['youtube', 'tiktok', 'instagram'],
            'tentor': 'instagram',
          },
        },
      });
      expect(p.sosmedWajib(PeranProgram.peserta), [PlatformSosmed.instagram, PlatformSosmed.youtube]);
      expect(p.sosmedWajib(PeranProgram.tentor), isEmpty);
      expect(p.sosmedWajib(PeranProgram.fasilitator), isEmpty);
      expect(p.tautanSosmed(PlatformSosmed.instagram), 'https://instagram.com/akun-lain');
      // Tautan yang tidak sah tidak pernah dibuka: tombol memakai akun bawaan.
      expect(p.tautanSosmed(PlatformSosmed.youtube), Kontrak.akunSosmedBawaanYoutube);
    });

    test('keMap memuat sosmed dan putaran dariMap stabil', () {
      final p = ProgramBimbel.dariMap('p', {
        'jenis': 'bimbel',
        'sosmed': {
          'akun': {'instagram': 'https://www.instagram.com/a', 'youtube': 'https://www.youtube.com/@b'},
          'wajib': {
            'peserta': ['instagram'],
            'tentor': <String>[],
            'fasilitator': ['youtube'],
          },
        },
      });
      final peta = p.keMap();
      expect(peta['sosmed'], {
        'akun': {'instagram': 'https://www.instagram.com/a', 'youtube': 'https://www.youtube.com/@b'},
        'wajib': {
          'peserta': ['instagram'],
          'tentor': <String>[],
          'fasilitator': ['youtube'],
        },
      });
      expect(ProgramBimbel.dariMap('p', peta).keMap(), peta);
      // Tanpa kunci: dikirim sebagai pengaturan tanpa syarat (artinya sama).
      final kosong = const ProgramBimbel(id: 'q').keMap()['sosmed'] as Map;
      expect((kosong['wajib'] as Map).values.every((v) => (v as List).isEmpty), isTrue);
    });
  });

  group('PendaftarProgram.buktiPath', () {
    test('hanya platform dikenal dengan teks tidak kosong', () {
      final d = PendaftarProgram.dariMap('u1', {
        'programId': 'p',
        'peran': 'peserta',
        'fotoPath': 'foto/p/u1/formal',
        'buktiPath': {'instagram': 'foto/p/u1/bukti-instagram', 'youtube': '', 'tiktok': 'x'},
      });
      expect(d.adaFoto, isTrue);
      expect(d.buktiPath, {PlatformSosmed.instagram: 'foto/p/u1/bukti-instagram'});
      expect(d.adaBukti(PlatformSosmed.instagram), isTrue);
      expect(d.adaBukti(PlatformSosmed.youtube), isFalse);
    });

    test('dokumen lama tanpa buktiPath terbaca kosong', () {
      final d = PendaftarProgram.dariMap('u1', {'programId': 'p'});
      expect(d.buktiPath, isEmpty);
      expect(d.adaFoto, isFalse);
    });
  });

  group('payload', () {
    final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 1, 2]);
    final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 3]);

    test('bukti dikirim per platform sebagai tipe dan base64; daftarProgram tidak mengirim foto atau fotoDari', () async {
      final fake = _fake();
      const data = DataStaf(peran: PeranProgram.tentor, nama: 'Budi');
      await fake.daftarProgram(
        programId: 'p',
        data: data,
        bukti: {PlatformSosmed.youtube: (bytes: jpeg, lebar: 1, tinggi: 1, tipe: 'image/jpeg'), PlatformSosmed.instagram: (bytes: png, lebar: 1, tinggi: 1, tipe: 'image/png')},
      );
      expect(fake.terakhir!.data, {
        'programId': 'p',
        'peran': 'tentor',
        'data': data.keMap(),
        'bukti': {
          'instagram': {'tipe': 'image/png', 'base64': base64Encode(png)},
          'youtube': {'tipe': 'image/jpeg', 'base64': base64Encode(jpeg)},
        },
      });
    });

    test('bentuk mentah lama: fotoDari masih diteruskan apa adanya (contoh kontrak)', () async {
      final fake = _fake();
      await fake.daftarProgramPeta(programId: 'p', peran: PeranProgram.tentor, data: const {}, fotoDari: 'program-lama');
      expect(fake.terakhir!.data['fotoDari'], 'program-lama');
    });

    test('tanpa bukti dan fotoDari: kunci tidak dikirim', () async {
      final fake = _fake();
      await fake.daftarProgramPeta(programId: 'p', peran: PeranProgram.peserta, data: const {});
      expect(fake.terakhir!.data.keys, unorderedEquals(['programId', 'peran', 'data']));
    });

    test('ambilFoto mengirim jenis hanya bila diisi', () async {
      final fake = _fake();
      await fake.ambilFoto('p', uid: 'u1');
      expect(fake.terakhir!.data, {'programId': 'p', 'uid': 'u1'});
      await fake.ambilFoto('p', uid: 'u1', jenis: JenisFoto.youtube);
      expect(fake.terakhir!.data, {'programId': 'p', 'uid': 'u1', 'jenis': 'youtube'});
      expect(JenisFoto.bukti(PlatformSosmed.instagram), JenisFoto.instagram);
      expect([for (final j in JenisFoto.values) j.nilai], [Kontrak.jenisFotoFormal, Kontrak.jenisFotoInstagram, Kontrak.jenisFotoYoutube]);
      expect([for (final p in PlatformSosmed.values) p.nilai], Kontrak.daftarPlatformSosmed);
    });
  });
}
