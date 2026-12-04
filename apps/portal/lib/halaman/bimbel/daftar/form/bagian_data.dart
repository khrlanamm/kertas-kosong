import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/validasi.dart' show hitungKarakterTeks;
import 'isian_form.dart';
import 'kolom.dart';
import 'ringkasan_akun.dart';

/// Bagian-bagian isian formulir pendaftaran. Semuanya stateless: keadaan ada di [IsianForm], dan perubahan memanggil
/// `ubah(...)` supaya layar membangun ulang dan draf tersimpan.

const double _jarak = Jarak.s3;

/// Data diri umum semua peran: nama, email (dari akun), nomor HP, alamat, kota.
class BagianDataDiri extends StatelessWidget {
  const BagianDataDiri({super.key, required this.isian, required this.email, required this.nonaktif});

  final IsianForm isian;
  final String email;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    final ringkasan = isian.diringkas.isNotEmpty;
    final isianTampil = <Widget>[
      if (!isian.ringkas(KolomAkun.nama))
        kolomTeks(
          kunci: const ValueKey('isian-nama'),
          controller: isian.nama,
          label: 'Nama lengkap',
          batas: Kontrak.batasNamaMaks,
          validator: (_) => isian.cekNama(),
          isiOtomatis: const [AutofillHints.name],
          aktif: !nonaktif,
          galatLangsung: isian.galatAwal.contains(KolomAkun.nama),
        ),
      // Email selalu dari akun; ikut ditampilkan di kartu ringkasan bila kartu itu ada.
      if (!ringkasan)
        TextFormField(
          key: const ValueKey('isian-email'),
          initialValue: email,
          readOnly: true,
          decoration: const InputDecoration(labelText: 'Email', helperText: 'Sesuai akun yang dipakai masuk.'),
        ),
      if (!isian.ringkas(KolomAkun.noHp))
        kolomTeks(
          kunci: const ValueKey('isian-nohp'),
          controller: isian.noHp,
          label: 'Nomor HP/WhatsApp',
          petunjuk: '08xxxxxxxxxx',
          jenis: TextInputType.phone,
          batas: 20,
          validator: (_) => isian.cekNoHp(),
          isiOtomatis: const [AutofillHints.telephoneNumber],
          aktif: !nonaktif,
          galatLangsung: isian.galatAwal.contains(KolomAkun.noHp),
        ),
      if (!isian.ringkas(KolomAkun.alamat))
        kolomTeks(
          kunci: const ValueKey('isian-alamat'),
          controller: isian.alamat,
          label: 'Alamat lengkap',
          bantuan: 'Minimal ${isian.seminar ? Kontrak.batasAlamatSeminarMin : Kontrak.batasAlamatMin} karakter.',
          batas: Kontrak.batasAlamatMaks,
          minBaris: 2,
          maksBaris: 4,
          validator: (_) => isian.cekAlamat(),
          isiOtomatis: const [AutofillHints.fullStreetAddress],
          aktif: !nonaktif,
          galatLangsung: isian.galatAwal.contains(KolomAkun.alamat),
        ),
      if (!isian.ringkas(KolomAkun.kota))
        kolomTeks(
          kunci: const ValueKey('isian-kota'),
          controller: isian.kota,
          label: 'Kota/kabupaten',
          batas: Kontrak.batasKotaMaks,
          validator: (_) => isian.cekKota(),
          isiOtomatis: const [AutofillHints.addressCity],
          aktif: !nonaktif,
          galatLangsung: isian.galatAwal.contains(KolomAkun.kota),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(BagianForm.dataDiri.judul),
        if (ringkasan) RingkasanAkun(isian: isian, email: email, nonaktif: nonaktif),
        if (ringkasan && isianTampil.isNotEmpty) ...[
          const SizedBox(height: Jarak.s4),
          Text('Lengkapi data berikut:', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: _jarak),
        ],
        for (final (i, w) in isianTampil.indexed) ...[if (i > 0) const SizedBox(height: _jarak), w],
      ],
    );
  }
}

/// Sekolah, kelas sekolah, dan 1-3 minat kampus dan jurusan (peserta dan seminar).
class BagianSekolahMinat extends StatelessWidget {
  const BagianSekolahMinat({super.key, required this.isian, required this.nonaktif});

  final IsianForm isian;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      JudulBagian(BagianForm.sekolahMinat.judul),
      // Kolom yang sah sejak dibuka ada di kartu "Data dari akun" (bagian Data diri), bukan di sini.
      if (!isian.ringkas(KolomAkun.sekolah)) ...[
        kolomTeks(
          kunci: const ValueKey('isian-sekolah'),
          controller: isian.sekolah,
          label: 'Asal sekolah',
          petunjuk: 'Contoh: SMAN 1 Dukun',
          batas: 150,
          validator: (_) => isian.cekSekolah(),
          aktif: !nonaktif,
          galatLangsung: isian.galatAwal.contains(KolomAkun.sekolah),
        ),
        const SizedBox(height: _jarak),
      ],
      if (!isian.ringkas(KolomAkun.kelas))
        DropdownButtonFormField<String>(
          style: Theme.of(context).textTheme.bodyLarge,
          key: ValueKey('isian-kelas-${isian.kelasSekolah ?? ''}'),
          initialValue: isian.kelasSekolah,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Kelas'),
          items: [for (final k in isian.opsiKelasSekolah) DropdownMenuItem(value: k, child: Text(k, overflow: TextOverflow.ellipsis))],
          onChanged: nonaktif ? null : (v) => isian.ubah(() => isian.kelasSekolah = v),
          validator: (_) => isian.cekKelasSekolah(),
        ),
      if (!isian.ringkas(KolomAkun.minat)) ..._minat(context),
    ],
  );

  List<Widget> _minat(BuildContext context) => [
      const JudulBagian('Minat jurusan dan kampus', keterangan: 'Isi 1-3 pilihan, urut dari yang paling diminati.', sub: true),
      for (var i = 0; i < isian.minat.length; i++)
        Padding(
          key: ObjectKey(isian.minat[i]),
          padding: const EdgeInsets.only(bottom: Jarak.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Pilihan ${i + 1}', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900)),
                  ),
                  if (isian.minat.length > 1)
                    IconButton(
                      tooltip: 'Hapus pilihan ${i + 1}',
                      onPressed: nonaktif ? null : () => isian.hapusMinat(i),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              kolomTeks(
                kunci: ValueKey('isian-minat-jurusan-$i'),
                controller: isian.minat[i].jurusan,
                label: 'Jurusan',
                petunjuk: 'Contoh: Kedokteran',
                batas: Kontrak.batasKotaMaks,
                validator: (_) => isian.cekMinatJurusan(i),
                aktif: !nonaktif,
              ),
              const SizedBox(height: Jarak.s2),
              kolomTeks(
                kunci: ValueKey('isian-minat-kampus-$i'),
                controller: isian.minat[i].kampus,
                label: 'Kampus',
                petunjuk: 'Contoh: UNAIR',
                batas: Kontrak.batasKotaMaks,
                validator: (_) => isian.cekMinatKampus(i),
                aktif: !nonaktif,
              ),
            ],
          ),
        ),
      if (isian.minat.length < Kontrak.batasMinatMaks)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('tombol-tambah-minat'),
            onPressed: nonaktif ? null : isian.tambahMinat,
            icon: const Icon(Icons.add),
            label: const Text('Tambah pilihan'),
          ),
        ),
  ];
}

/// Tanggal lahir, status eligible SNBP, dan nomor SNBP (peserta bimbel).
class BagianPelengkap extends StatelessWidget {
  const BagianPelengkap({super.key, required this.isian, required this.nonaktif});

  final IsianForm isian;
  final bool nonaktif;

  Future<void> _pilihTanggal(BuildContext context) async {
    final sekarang = isian.sekarang();
    final awal = DateTime.tryParse(isian.tanggalLahir ?? '') ?? DateTime(sekarang.year - 17, 1, 1);
    final t = await showDatePicker(
      context: context,
      initialDate: awal,
      firstDate: DateTime(sekarang.year - 30),
      lastDate: DateTime(sekarang.year - 12, 12, 31),
      initialEntryMode: DatePickerEntryMode.input,
      helpText: 'Tanggal lahir',
    );
    if (t != null) isian.ubah(() => isian.tanggalLahir = DateFormat('yyyy-MM-dd').format(t));
  }

  @override
  Widget build(BuildContext context) {
    final tl = isian.tanggalLahir;
    final tanggal = tl == null ? null : Fase.tanggal(tl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(BagianForm.pelengkap.judul),
        if (!isian.ringkas(KolomAkun.tanggalLahir)) ...[_tanggalLahir(context, tl, tanggal), const SizedBox(height: Jarak.s4)],
        if (!isian.ringkas(KolomAkun.snbp)) ..._snbp(context),
      ],
    );
  }

  Widget _tanggalLahir(BuildContext context, String? tl, DateTime? tanggal) => FormField<String>(
          key: ValueKey('isian-tanggal-lahir-${tl ?? ''}'),
          initialValue: tl,
          validator: (_) => isian.cekTanggalLahir(),
          builder: (f) => Semantics(
            button: true,
            label: 'Tanggal lahir',
            child: InkWell(
              onTap: nonaktif ? null : () => _pilihTanggal(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Tanggal lahir',
                    helperText: 'Dipakai untuk membantu mengakses hasil UTBK nanti.',
                    helperMaxLines: 3,
                    errorText: f.errorText,
                    suffixIcon: const Icon(Icons.calendar_month),
                  ),
                  child: Text(tanggal == null ? 'Pilih tanggal' : DateFormat('d MMMM y', 'id_ID').format(tanggal)),
                ),
              ),
            ),
          ),
        );

  List<Widget> _snbp(BuildContext context) => [
        FormField<String>(
          key: ValueKey('isian-eligible-${isian.eligible ?? ''}'),
          initialValue: isian.eligible,
          validator: (_) => isian.cekEligible(),
          builder: (f) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Apakah sekolahmu eligible (punya kuota) SNBP, dan kamu termasuk siswa eligible?'),
              RadioGroup<String>(
                groupValue: isian.eligible,
                onChanged: (v) {
                  if (nonaktif) return;
                  isian.ubah(() => isian.eligible = v);
                },
                child: const Column(
                  children: [
                    RadioListTile<String>(value: 'ya', title: Text('Ya, saya eligible SNBP'), contentPadding: EdgeInsets.zero),
                    RadioListTile<String>(value: 'tidak', title: Text('Tidak eligible'), contentPadding: EdgeInsets.zero),
                    RadioListTile<String>(value: 'belumTahu', title: Text('Belum tahu'), contentPadding: EdgeInsets.zero),
                  ],
                ),
              ),
              if (f.hasError) Padding(padding: const EdgeInsets.only(left: Jarak.s3), child: Text(f.errorText!, style: gayaGalat(context))),
            ],
          ),
        ),
        if (isian.eligible == 'ya') ...[
          const SizedBox(height: Jarak.s2),
          kolomTeks(
            kunci: const ValueKey('isian-nomor-snbp'),
            controller: isian.nomorSnbp,
            label: 'Nomor pendaftaran SNBP',
            bantuan: 'Nomor dari akun SNPMB saat mendaftar SNBP.',
            batas: Kontrak.batasNomorSnbpMaks + 10,
            validator: (_) => isian.cekNomorSnbp(),
            aktif: !nonaktif,
            galatLangsung: isian.galatAwal.contains(KolomAkun.snbp),
          ),
        ],
      ];
}

/// Data orang tua atau wali; hanya tampil bila peserta berusia di bawah 18 tahun hari ini.
class BagianWali extends StatelessWidget {
  const BagianWali({super.key, required this.isian, required this.nonaktif});

  final IsianForm isian;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    if (!isian.perluWali) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(
          BagianForm.wali.judul,
          keterangan: 'Wajib diisi karena kamu berusia di bawah 18 tahun. Pastikan orang tua atau wali sudah mengizinkan.',
        ),
        kolomTeks(
          kunci: const ValueKey('isian-wali-nama'),
          controller: isian.namaWali,
          label: 'Nama orang tua atau wali',
          batas: Kontrak.batasNamaMaks,
          validator: (_) => isian.cekNamaWali(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: _jarak),
        kolomTeks(
          kunci: const ValueKey('isian-wali-hp'),
          controller: isian.hpWali,
          label: 'Nomor HP orang tua atau wali',
          petunjuk: '08xxxxxxxxxx',
          jenis: TextInputType.phone,
          batas: 20,
          validator: (_) => isian.cekHpWali(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: _jarak),
        kolomTeks(
          kunci: const ValueKey('isian-wali-hubungan'),
          controller: isian.hubunganWali,
          label: 'Hubungan dengan kamu',
          petunjuk: 'Contoh: Ibu, Ayah, Kakak',
          batas: Kontrak.batasWaliHubunganMaks,
          validator: (_) => isian.cekHubunganWali(),
          aktif: !nonaktif,
        ),
      ],
    );
  }
}

/// Surat motivasi 100-3000 karakter dengan penghitung.
class BagianMotivasi extends StatelessWidget {
  const BagianMotivasi({super.key, required this.isian, required this.nonaktif});

  final IsianForm isian;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    final n = hitungKarakterTeks(isian.motivasi.text);
    final cukup = n >= Kontrak.batasSuratMotivasiMin && n <= Kontrak.batasSuratMotivasiMaks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(
          BagianForm.motivasi.judul,
          keterangan: 'Ceritakan kenapa kamu ingin ikut dan apa yang ingin kamu capai. Tulis dengan kata-katamu sendiri.',
        ),
        kolomTeks(
          kunci: const ValueKey('isian-motivasi'),
          controller: isian.motivasi,
          label: 'Surat motivasi',
          minBaris: 6,
          maksBaris: 14,
          validator: (_) => isian.cekMotivasi(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: Jarak.s1),
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(left: Jarak.s3),
            child: Text(
              '$n karakter (minimal ${Kontrak.batasSuratMotivasiMin}, maksimal ${Kontrak.batasSuratMotivasiMaks})${cukup ? '. Sudah cukup.' : ''}',
              key: const ValueKey('penghitung-motivasi'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cukup ? Nada.sukses.ikon : Warna.teksRedup, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kampus, jurusan, angkatan, pilihan mapel 1-3, pengalaman, dan kesanggupan (tentor dan fasilitator).
class BagianStaf extends StatelessWidget {
  const BagianStaf({super.key, required this.isian, required this.program, required this.nonaktif});

  final IsianForm isian;
  final ProgramBimbel program;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    final penuh = isian.pilihanMapel.length >= Kontrak.batasPilihanMapelMaks;
    final peran = isian.peran.label.toLowerCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(BagianForm.kuliah.judul),
        kolomTeks(
          kunci: const ValueKey('isian-kampus'),
          controller: isian.kampus,
          label: 'Kampus',
          petunjuk: 'Contoh: Universitas Airlangga',
          batas: Kontrak.batasKotaMaks,
          validator: (_) => isian.cekKampus(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: _jarak),
        kolomTeks(
          kunci: const ValueKey('isian-jurusan'),
          controller: isian.jurusan,
          label: 'Jurusan',
          batas: Kontrak.batasKotaMaks,
          validator: (_) => isian.cekJurusan(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: _jarak),
        kolomTeks(
          kunci: const ValueKey('isian-angkatan'),
          controller: isian.angkatan,
          label: 'Angkatan',
          petunjuk: 'Contoh: 2023',
          bantuan: 'Tahun masuk kuliah, 4 digit.',
          jenis: TextInputType.number,
          batas: 4,
          validator: (_) => isian.cekAngkatan(),
          aktif: !nonaktif,
        ),
        JudulBagian('Mapel yang kamu pilih', keterangan: 'Pilih 1 sampai ${Kontrak.batasPilihanMapelMaks} mapel yang ingin kamu pegang sebagai $peran.', sub: true),
        FormField<List<String>>(
          key: ValueKey('isian-mapel-${isian.pilihanMapel.join(',')}'),
          initialValue: isian.pilihanMapel,
          validator: (_) => isian.cekMapel(),
          builder: (f) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (program.mapel.isEmpty) const Text('Mapel program belum diatur panitia.'),
              for (final m in program.mapel)
                CheckboxListTile(
                  key: ValueKey('mapel-${m.id}'),
                  value: isian.pilihanMapel.contains(m.id),
                  onChanged: nonaktif || (penuh && !isian.pilihanMapel.contains(m.id))
                      ? null
                      : (v) {
                          isian.pilihMapel(m.id, v ?? false);
                          f.didChange(isian.pilihanMapel);
                        },
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.nama),
                ),
              if (penuh)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s1),
                  child: Text('Sudah ${Kontrak.batasPilihanMapelMaks} mapel. Lepas satu untuk memilih yang lain.', style: Theme.of(context).textTheme.bodySmall),
                ),
              if (f.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s1, left: Jarak.s3),
                  child: Text(f.errorText!, style: gayaGalat(context)),
                ),
            ],
          ),
        ),
        const SizedBox(height: Jarak.s5),
        kolomTeks(
          kunci: const ValueKey('isian-pengalaman'),
          controller: isian.pengalaman,
          // Label pendek supaya tidak terpotong di ponsel; cakupannya dijelaskan di teks bantuan.
          label: 'Pengalaman mengajar (tidak wajib)',
          bantuan: 'Termasuk pengalaman mendampingi belajar. Maksimal ${Kontrak.batasPengalamanMaks} karakter.',
          minBaris: 3,
          maksBaris: 8,
          validator: (_) => isian.cekPengalaman(),
          aktif: !nonaktif,
        ),
      ],
    );
  }
}

/// Pertanyaan tambahan dari panitia untuk peran ini.
class BagianTambahan extends StatelessWidget {
  const BagianTambahan({super.key, required this.isian, required this.pertanyaan, required this.nonaktif});

  final IsianForm isian;
  final List<Pertanyaan> pertanyaan;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    if (pertanyaan.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(BagianForm.pertanyaan.judul),
        for (final (i, q) in pertanyaan.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : _jarak),
            child: kolomTeks(
              kunci: ValueKey('isian-tambahan-${q.id}'),
              controller: isian.jawaban(q.id),
              label: q.wajib ? q.label : '${q.label} (tidak wajib)',
              bantuan: 'Maksimal ${q.maks} karakter.',
              batas: q.maks,
              minBaris: 2,
              maksBaris: 6,
              validator: (_) => isian.cekJawaban(q),
              aktif: !nonaktif,
            ),
          ),
      ],
    );
  }
}
