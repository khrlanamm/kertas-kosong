import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram;
import 'package:portal/util/bimbel/kesiapan_ui.dart' show ButirKesiapan, TombolPerbaiki;
import 'package:portal/util/bimbel/tanggal_lewat.dart';

/// 20 Februari 2027 pukul 10.00 WIB.
final _sekarang = DateTime.utc(2027, 2, 20, 3);
final _buka = DateTime.utc(2027, 1, 5);

/// Tutup pukul 23.59 WIB pada tanggal [hari] Februari 2027.
DateTime _tutup(int hari) => DateTime.utc(2027, 2, hari, 16, 59);

ProgramBimbel _program({
  JenisProgram jenis = JenisProgram.bimbel,
  StatusProgram status = StatusProgram.draf,
  DateTime? berakhir,
  List<Fase> fase = const [Fase(no: 1, nama: 'Fase 1', mulai: '2027-03-01', selesai: '2027-03-14')],
  Map<PeranProgram, AturanPeran> aturan = const {},
}) => ProgramBimbel(id: 'p', jenis: jenis, status: status, berakhir: berakhir, fase: fase, aturanPerPeran: aturan);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  List<ButirKesiapan> butir(ProgramBimbel p) => butirTanggalLewat(p, _sekarang);
  String? bagian(ButirKesiapan b) => TombolPerbaiki(kode: b.kode, pesan: b.pesan, langkah: b.langkah, blokir: false).bagian;

  const faseLewat = [
    Fase(no: 1, nama: 'Fase 1', mulai: '2027-01-04', selesai: '2027-01-17'),
    Fase(no: 2, nama: 'Fase 2', mulai: '2027-02-06', selesai: '2027-02-19'),
  ];
  final semuaTutup = {for (final p in PeranProgram.values) p: AturanPeran(buka: _buka, tutup: _tutup(18))};

  test('program sudah berakhir: satu butir di langkah Info, tanpa mengulang fase dan pendaftarannya', () {
    final hasil = butir(_program(berakhir: _tutup(19), fase: faseLewat, aturan: semuaTutup)).single;
    expect(hasil.pesan, 'Program sudah berakhir sejak 19 Februari 2027, jadi tidak ada yang bisa mendaftar atau absen. Periksa tahunnya.');
    expect(hasil.langkah, 'info');
  });

  test('semua fase sudah lewat tetapi program belum berakhir: satu butir di langkah Struktur', () {
    final hasil = butir(_program(berakhir: _tutup(26), fase: faseLewat, aturan: semuaTutup)).single;
    expect(hasil.pesan, 'Semua fase sudah lewat (19 Februari 2027). Periksa tanggalnya.');
    expect(hasil.langkah, 'struktur');
  });

  test('pendaftaran yang sudah tutup disebut per peran; yang masih dibuka atau belum bertanggal tidak', () {
    final hasil = butir(
      _program(
        berakhir: DateTime.utc(2027, 4, 1),
        aturan: {
          PeranProgram.peserta: AturanPeran(buka: _buka, tutup: _tutup(20)),
          PeranProgram.tentor: AturanPeran(buka: _buka, tutup: _tutup(18)),
          PeranProgram.fasilitator: AturanPeran(tutup: _tutup(18)),
        },
      ),
    ).single;
    expect(hasil.pesan, 'Pendaftaran tentor sudah ditutup sejak 18 Februari 2027.');
    expect((hasil.langkah, bagian(hasil)), ('pendaftaran', 'tentor'));
    expect([for (final b in butir(_program(aturan: semuaTutup))) bagian(b)], ['peserta', 'tentor', 'fasilitator']);
  });

  test('seminar yang pendaftarannya sudah tutup ikut disebut', () {
    final p = _program(jenis: JenisProgram.seminar, fase: const [], aturan: {PeranProgram.peserta: AturanPeran(buka: _buka, tutup: _tutup(18))});
    expect(butir(p).single.pesan, 'Pendaftaran peserta sudah ditutup sejak 18 Februari 2027.');
  });

  test('semua tanggal masih di depan, belum diisi, atau program bukan draf: tidak ada butir', () {
    final depan = {for (final p in PeranProgram.values) p: AturanPeran(buka: _buka, tutup: _tutup(28))};
    expect(butir(_program(berakhir: DateTime.utc(2027, 4, 1), aturan: depan)), isEmpty);
    expect(butir(_program(fase: const [])), isEmpty);
    for (final status in [StatusProgram.terbit, StatusProgram.selesai, StatusProgram.dihapus]) {
      expect(butir(_program(status: status, berakhir: _tutup(19), fase: faseLewat, aturan: semuaTutup)), isEmpty, reason: status.nilai);
    }
  });
}
