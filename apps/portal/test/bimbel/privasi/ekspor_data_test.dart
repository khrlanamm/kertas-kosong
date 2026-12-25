import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/model.dart' show HasilSubtes, Pengguna, Sesi;
import 'package:portal/halaman/bimbel/privasi/data_saya_provider.dart';
import 'package:portal/halaman/bimbel/privasi/ekspor_data.dart';

import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_privasi.dart';

DataSaya _data({
  AsyncValue<Skor?>? skor,
  AsyncValue<List<Koreksi>>? koreksi,
  AsyncValue<PendaftarProgram?>? pendaftar,
  Keanggotaan? anggota,
  List<Sesi> tryout = const [],
  Pengguna? profil,
}) => DataSaya(
  uid: uidSaya,
  pengguna: AsyncData(profil ?? penggunaContoh()),
  keanggotaan: AsyncData(anggota),
  pendaftar: pendaftar ?? AsyncData(pendaftarPeserta()),
  skor: skor ?? AsyncData(skorSaya()),
  peringkat: const AsyncData([]),
  absen: AsyncData([
    Absen(
      id: 'A_pu_1_$uidSaya',
      uid: uidSaya,
      pertemuanId: 'A_pu_1',
      mapel: 'pu',
      fase: 1,
      waktu: DateTime.utc(2027, 2, 1, 3),
      poinDasar: 10,
      poinBonus: 2,
      bonusOlehUid: 'uid-pengurus-rahasia',
    ),
  ]),
  koreksi: koreksi ?? AsyncData([Koreksi(id: 'k1', uid: uidSaya, delta: 3, alasan: 'bagus', olehUid: 'uid-pengurus-rahasia')]),
  abstrak: const AsyncData([]),
  tryout: AsyncData(tryout),
  pendaftaranLain: const AsyncData([]),
);

Map<String, dynamic> _urai(DataSaya d) => jsonDecode(bangunJsonDataSaya(d, waktu: DateTime.utc(2027, 3, 15, 5), versiPortal: 'uji-1')) as Map<String, dynamic>;

void main() {
  test('nama berkas memakai tanggal WIB, bukan UTC', () {
    expect(namaBerkasDataSaya(DateTime.utc(2027, 3, 15, 5)), 'data-saya-2027-03-15.json');
    expect(namaBerkasDataSaya(DateTime.utc(2027, 3, 15, 17, 30)), 'data-saya-2027-03-16.json');
    expect(namaBerkasDataSaya(DateTime.utc(2027, 1, 1, 0)), 'data-saya-2027-01-01.json');
  });

  test('hasil tryout memuat jumlah benar, kosong, dan skor tiap subtes', () {
    final berkas = _urai(
      _data(
        tryout: const [
          Sesi(id: 'u1_x', uid: uidSaya, ujianId: 'u1', selesai: true, hasil: {'pu': HasilSubtes(benar: 12, jumlah: 20, kosong: 3, skor: 512.3)}),
        ],
      ),
    );
    expect(jsonEncode(berkas), contains('"hasilPerSubtes":{"pu":{"benar":12,"kosong":3,"jumlah":20,"skor":512.3}}'));
  });

  test('berkas memuat judul, tanggal, versi, dan tidak memuat uid pengurus', () {
    final j = _urai(_data(anggota: keanggotaanPesertaContoh()));
    expect(j['judul'], 'Data saya di Portal Ayo Kuliah');
    expect(j['diunduhPada'], '2027-03-15T05:00:00.000Z');
    expect(j['versiPortal'], 'uji-1');
    expect(j['versiKebijakan'], Kontrak.versiKebijakan);
    // Tanpa keterangan Foto Profil: kuncinya tidak ditulis.
    expect(j.containsKey('adaFotoAkun'), isFalse);
    expect(j['profil']['sekolah'], 'SMA Contoh 1');
    expect(j['keanggotaan']['peran'], 'peserta');
    expect(j['riwayatHadir'].single['poinBonus'], 2);
    expect(j['koreksiPoin'].single['poin'], 3);
    expect(jsonEncode(j), isNot(contains('uid-pengurus-rahasia')));
    expect(jsonEncode(j), isNot(contains('catatanInternal')));
    expect(jsonEncode(j), isNot(contains('fotoPath')));
  });

  test('adaFotoAkun hanya berupa tanda, tanpa gambar', () {
    final d = _data(anggota: keanggotaanPesertaContoh());
    String json(bool? ada) => bangunJsonDataSaya(d, waktu: DateTime.utc(2027, 3, 15, 5), versiPortal: 'uji-1', adaFotoAkun: ada);
    expect((jsonDecode(json(true)) as Map)['adaFotoAkun'], isTrue);
    expect((jsonDecode(json(false)) as Map)['adaFotoAkun'], isFalse);
    expect((jsonDecode(json(null)) as Map).containsKey('adaFotoAkun'), isFalse);
    expect(json(true).toLowerCase(), isNot(contains('base64')));
  });

  test('tanpa keanggotaan dan pendaftaran: kunci ada dengan nilai null', () {
    final j = _urai(_data(pendaftar: const AsyncData(null), skor: const AsyncData(null)));
    expect(j.containsKey('keanggotaan'), isTrue);
    expect(j['keanggotaan'], isNull);
    expect(j['pendaftaran'], isNull);
    expect(j['poin'], isNull);
  });

  test('pendaftaran staf memuat data staf dan persetujuannya', () {
    final j = _urai(_data(pendaftar: AsyncData(pendaftarTentor())));
    final data = j['pendaftaran']['data'] as Map<String, dynamic>;
    expect(data['jenjang'], Kontrak.jenjangS1);
    expect(data['kampus'], 'Universitas Contoh');
    expect(data['pilihanMapel'], ['pk', 'pm']);
    expect(data['setuju']['tampilTim'], isTrue);
    expect(data['setuju']['pada'], '2027-01-05T03:00:00.000Z');
  });

  test('profil di unduhan hanya memuat kolom yang berlaku, tanpa data wali atau SNBP', () {
    final profil = _urai(_data(anggota: keanggotaanPesertaContoh()))['profil'] as Map<String, dynamic>;
    for (final k in ['wali', 'eligibleSnbp', 'nomorSnbp', 'negara', 'kotaLuar', 's1', 's2', 'tahunLulus']) {
      expect(profil.containsKey(k), isFalse, reason: k);
    }
  });

  test('waktu persetujuan profil ikut di unduhan bila tercatat', () {
    Object? pada(Map<String, Object?> isi) {
      final d = _data(profil: Pengguna.dariMap(uidSaya, {...penggunaContoh().keSimpan(), ...isi}));
      return (_urai(d)['profil'] as Map<String, dynamic>)['setujuPada'];
    }

    expect(pada({'setujuPada': Timestamp.fromDate(DateTime.utc(2027, 1, 5, 3))}), '2027-01-05T03:00:00.000Z');
    expect(pada(const {}), isNull);
    expect((_urai(_data())['profil'] as Map<String, dynamic>).containsKey('setujuPada'), isFalse);
  });

  test('bagian memuat dilewati dan bagian galat dicatat', () {
    final d = _data(skor: const AsyncLoading(), koreksi: AsyncError<List<Koreksi>>(Exception('x'), StackTrace.empty));
    expect(d.masihMemuat, isTrue);
    expect(d.bagianGagal, ['koreksiPoin']);
    final j = _urai(d);
    expect(j.containsKey('poin'), isFalse);
    expect(j.containsKey('koreksiPoin'), isFalse);
    expect(j['bagianGagalDimuat'], ['koreksiPoin']);
  });
}
