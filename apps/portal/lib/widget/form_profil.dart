import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/bimbel/kontrak.dart';
import '../data/bimbel/model_program.dart' show Fase;
import '../data/model.dart' show Minat, Wali;
import '../tema.dart';
import 'validasi_akun.dart';

/// Isi formulir profil yang disimpan. Kolom pelengkap ([alamat] sampai [wali]) hanya diisi formulir [FormProfil.lengkap];
/// di formulir singkat (melengkapi profil pertama kali) nilainya kosong dan diabaikan pemanggil.
typedef DataProfil = ({
  String nama,
  String sekolah,
  String kelas,
  String kota,
  String noHp,
  String alamat,
  String tanggalLahir,
  List<Minat> minat,
  String eligibleSnbp,
  String nomorSnbp,
  Wali wali,
});

const pilihanKelas = ['Kelas XII', 'Kelas XI', 'Kelas X', 'Alumni (lulus 1 tahun lalu)', 'Alumni (lulus 2 tahun lalu)', 'Lainnya'];

/// Satu pilihan kampus dan jurusan di formulir profil.
class _BarisMinat {
  _BarisMinat([String kampus = '', String jurusan = '']) : kampus = TextEditingController(text: kampus), jurusan = TextEditingController(text: jurusan);

  final TextEditingController kampus;
  final TextEditingController jurusan;

  bool get kosong => kampus.text.trim().isEmpty && jurusan.text.trim().isEmpty;

  void buang() {
    kampus.dispose();
    jurusan.dispose();
  }
}

/// Formulir data akun. Formulir singkat (bawaan) dipakai saat melengkapi profil pertama kali: nama, sekolah, kelas, kota,
/// dan nomor HP. [lengkap] (halaman Profil) menambah alamat, minat jurusan dan kampus, tanggal lahir, status SNBP, dan
/// orang tua atau wali: semua data akun yang dipakai formulir pendaftaran, yang hanya bisa diubah di sini.
///
/// Validatornya sama dengan formulir pendaftaran (`validasi_akun.dart`). Nama, sekolah, kelas, dan kota wajib; kolom lain
/// boleh kosong di sini (formulir pendaftaran yang menolak bila masih kosong), tetapi yang terisi harus sah.
class FormProfil extends StatefulWidget {
  const FormProfil({
    super.key,
    this.nama = '',
    this.sekolah = '',
    this.kelas = '',
    this.kota = '',
    this.noHp = '',
    this.alamat = '',
    this.tanggalLahir = '',
    this.minat = const [],
    this.eligibleSnbp = '',
    this.nomorSnbp = '',
    this.wali,
    this.lengkap = false,
    this.sekarang,
    this.validasiAwal = false,
    required this.tombol,
    required this.sibuk,
    required this.onSimpan,
    this.mintaPersetujuan = false,
    this.urlPrivasi,
  });

  final String nama;
  final String sekolah;
  final String kelas;
  final String kota;
  final String noHp;
  final String alamat;
  final String tanggalLahir;
  final List<Minat> minat;
  final String eligibleSnbp;
  final String nomorSnbp;
  final Wali? wali;

  /// Tampilkan semua kolom data akun (halaman Profil).
  final bool lengkap;

  /// Jam (server) untuk memeriksa tanggal lahir; bawaannya jam perangkat.
  final DateTime Function()? sekarang;

  /// Tandai kolom yang tidak sah sejak dibuka (mis. datang dari formulir pendaftaran lewat "Lengkapi di profil").
  final bool validasiAwal;
  final String tombol;
  final bool sibuk;
  final bool mintaPersetujuan;
  final String? urlPrivasi;
  final Future<void> Function(DataProfil data) onSimpan;

  @override
  State<FormProfil> createState() => _FormProfilState();
}

class _FormProfilState extends State<FormProfil> {
  final _form = GlobalKey<FormState>();
  late final _nama = TextEditingController(text: widget.nama);
  late final _sekolah = TextEditingController(text: widget.sekolah);
  late final _kota = TextEditingController(text: widget.kota);
  late final _noHp = TextEditingController(text: widget.noHp);
  late final _alamat = TextEditingController(text: widget.alamat);
  late final _nomorSnbp = TextEditingController(text: widget.nomorSnbp);
  late final _namaWali = TextEditingController(text: widget.wali?.nama ?? '');
  late final _hpWali = TextEditingController(text: widget.wali?.noHp ?? '');
  late final _hubunganWali = TextEditingController(text: widget.wali?.hubungan ?? '');
  late String? _kelas = widget.kelas.isEmpty ? null : widget.kelas;
  late String _tanggalLahir = widget.tanggalLahir;
  late String? _eligible = widget.eligibleSnbp.isEmpty ? null : widget.eligibleSnbp;
  late final List<_BarisMinat> _minat = _awalMinat();
  bool _setuju = false;
  bool _izinWali = false;

  List<_BarisMinat> _awalMinat() {
    final isi = widget.minat.where((m) => m.kampus.isNotEmpty || m.jurusan.isNotEmpty).take(Kontrak.batasMinatMaks).toList();
    return isi.isEmpty ? [_BarisMinat()] : [for (final m in isi) _BarisMinat(m.kampus, m.jurusan)];
  }

  DateTime _sekarang() => (widget.sekarang ?? DateTime.now)();

  @override
  void dispose() {
    for (final c in [_nama, _sekolah, _kota, _noHp, _alamat, _nomorSnbp, _namaWali, _hpWali, _hubunganWali]) {
      c.dispose();
    }
    for (final b in _minat) {
      b.buang();
    }
    super.dispose();
  }

  /// Kolom yang boleh kosong: kosong sah, yang terisi diperiksa [cek].
  static String? _opsional(String? v, String? Function(String) cek) => (v ?? '').trim().isEmpty ? null : cek(v!);

  Future<void> _kirim() async {
    if (!_form.currentState!.validate()) return;
    final lengkap = widget.lengkap;
    final eligible = lengkap ? (_eligible ?? '') : '';
    await widget.onSimpan((
      nama: _nama.text.trim(),
      sekolah: _sekolah.text.trim(),
      kelas: _kelas ?? '',
      kota: _kota.text.trim(),
      noHp: bentukNoHp(_noHp.text),
      alamat: lengkap ? _alamat.text.trim() : '',
      tanggalLahir: lengkap ? _tanggalLahir : '',
      minat: lengkap ? [for (final b in _minat) if (!b.kosong) Minat(b.kampus.text.trim(), b.jurusan.text.trim())] : const [],
      eligibleSnbp: eligible,
      // Nomor SNBP hanya berarti bila eligible; selain itu dikosongkan seperti salinan profil dari server.
      nomorSnbp: eligible == 'ya' ? normalNomorSnbp(_nomorSnbp.text) : '',
      wali: lengkap ? Wali(_namaWali.text.trim(), _hpWali.text.trim().isEmpty ? '' : bentukNoHp(_hpWali.text), _hubunganWali.text.trim()) : const Wali('', ''),
    ));
  }

  void _tambahMinat() {
    if (_minat.length >= Kontrak.batasMinatMaks) return;
    setState(() => _minat.add(_BarisMinat()));
  }

  void _hapusMinat(int i) {
    if (_minat.length <= 1) return;
    setState(() => _minat.removeAt(i).buang());
  }

  Future<void> _pilihTanggal() async {
    final sekarang = _sekarang();
    final awal = Fase.tanggal(_tanggalLahir) ?? DateTime(sekarang.year - 17, 1, 1);
    final batasAwal = DateTime(sekarang.year - Kontrak.batasUsiaPesertaMaks);
    final batasAkhir = DateTime(sekarang.year - Kontrak.batasUsiaPesertaMin, 12, 31);
    final t = await showDatePicker(
      context: context,
      initialDate: awal.isBefore(batasAwal) ? batasAwal : (awal.isAfter(batasAkhir) ? batasAkhir : awal),
      firstDate: batasAwal,
      lastDate: batasAkhir,
      initialEntryMode: DatePickerEntryMode.input,
      helpText: KolomAkun.tanggalLahir.label,
    );
    if (t != null && mounted) setState(() => _tanggalLahir = DateFormat('yyyy-MM-dd').format(t));
  }

  Widget _teks({
    required String kunci,
    required TextEditingController controller,
    required String label,
    String? Function(String?)? validator,
    String? petunjuk,
    String? bantuan,
    int? batas,
    TextInputType? jenis,
    int maksBaris = 1,
  }) => TextFormField(
    key: ValueKey(kunci),
    controller: controller,
    maxLength: batas,
    maxLines: maksBaris,
    minLines: 1,
    keyboardType: jenis ?? (maksBaris > 1 ? TextInputType.multiline : null),
    decoration: InputDecoration(labelText: label, hintText: petunjuk, helperText: bantuan, helperMaxLines: 3, errorMaxLines: 3, counterText: ''),
    validator: validator,
  );

  Widget _subjudul(BuildContext context, String judul, {String? keterangan}) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s6, bottom: Jarak.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(judul, style: tema.titleSmall)),
          if (keterangan != null) ...[const SizedBox(height: Jarak.s1), Text(keterangan, style: tema.bodySmall)],
        ],
      ),
    );
  }

  List<Widget> _kolomLengkap(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final galatWarna = Theme.of(context).colorScheme.error;
    final tanggal = Fase.tanggal(_tanggalLahir);
    return [
      _subjudul(context, KolomAkun.minat.label, keterangan: 'Isi 1-3 pilihan, urut dari yang paling diminati.'),
      for (var i = 0; i < _minat.length; i++)
        Padding(
          key: ObjectKey(_minat[i]),
          padding: const EdgeInsets.only(bottom: Jarak.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Pilihan ${i + 1}', style: tema.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900))),
                  if (_minat.length > 1) IconButton(tooltip: 'Hapus pilihan ${i + 1}', onPressed: () => _hapusMinat(i), icon: const Icon(Icons.close)),
                ],
              ),
              _teks(
                kunci: 'profil-minat-jurusan-$i',
                controller: _minat[i].jurusan,
                label: 'Jurusan',
                petunjuk: 'Contoh: Kedokteran',
                batas: Kontrak.batasKotaMaks,
                validator: (_) => cekMinatJurusan(_minat[i].kampus.text, _minat[i].jurusan.text),
              ),
              const SizedBox(height: Jarak.s2),
              _teks(
                kunci: 'profil-minat-kampus-$i',
                controller: _minat[i].kampus,
                label: 'Kampus',
                petunjuk: 'Contoh: UNAIR',
                batas: Kontrak.batasKotaMaks,
                validator: (_) => cekMinatKampus(_minat[i].kampus.text, _minat[i].jurusan.text),
              ),
            ],
          ),
        ),
      if (_minat.length < Kontrak.batasMinatMaks)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(key: const ValueKey('profil-tambah-minat'), onPressed: _tambahMinat, icon: const Icon(Icons.add), label: const Text('Tambah pilihan')),
        ),
      _subjudul(context, 'Data pelengkap bimbel', keterangan: 'Dipakai formulir pendaftaran peserta bimbel.'),
      FormField<String>(
        key: ValueKey('profil-tanggal-lahir-$_tanggalLahir'),
        initialValue: _tanggalLahir,
        validator: (_) => _opsional(_tanggalLahir, (v) => cekTanggalLahir(v, _sekarang())),
        builder: (f) => Semantics(
          button: true,
          label: KolomAkun.tanggalLahir.label,
          child: InkWell(
            onTap: _pilihTanggal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: KolomAkun.tanggalLahir.label,
                  helperText: 'Dipakai untuk membantu mengakses hasil UTBK nanti.',
                  helperMaxLines: 3,
                  errorText: f.errorText,
                  errorMaxLines: 3,
                  suffixIcon: const Icon(Icons.calendar_month),
                ),
                child: Text(tanggal == null ? (_tanggalLahir.isEmpty ? 'Pilih tanggal' : _tanggalLahir) : DateFormat('d MMMM y', 'id_ID').format(tanggal)),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: Jarak.s4),
      FormField<String>(
        key: ValueKey('profil-eligible-${_eligible ?? ''}'),
        initialValue: _eligible,
        validator: (_) => _opsional(_eligible, cekEligible),
        builder: (f) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Apakah sekolahmu eligible (punya kuota) SNBP, dan kamu termasuk siswa eligible?'),
            RadioGroup<String>(
              groupValue: _eligible,
              onChanged: (v) => setState(() => _eligible = v),
              child: Column(
                children: [
                  for (final e in labelEligibleSnbp.entries)
                    RadioListTile<String>(key: ValueKey('profil-eligible-pilih-${e.key}'), value: e.key, title: Text(e.value), contentPadding: EdgeInsets.zero),
                ],
              ),
            ),
            if (f.hasError) Text(f.errorText!, style: tema.bodySmall?.copyWith(color: galatWarna)),
          ],
        ),
      ),
      if (_eligible == 'ya') ...[
        const SizedBox(height: Jarak.s2),
        _teks(
          kunci: 'profil-nomor-snbp',
          controller: _nomorSnbp,
          label: KolomAkun.nomorSnbp.label,
          bantuan: 'Nomor dari akun SNPMB saat mendaftar SNBP.',
          batas: Kontrak.batasNomorSnbpMaks + 10,
          validator: (_) => cekNomorSnbp('ya', _nomorSnbp.text),
        ),
      ],
      _subjudul(context, 'Orang tua atau wali', keterangan: 'Wajib untuk peserta bimbel yang berusia di bawah 18 tahun. Pastikan orang tua atau wali sudah mengizinkan.'),
      _teks(kunci: 'profil-wali-nama', controller: _namaWali, label: KolomAkun.namaWali.label, batas: Kontrak.batasNamaMaks),
      const SizedBox(height: Jarak.s3),
      _teks(
        kunci: 'profil-wali-hp',
        controller: _hpWali,
        label: KolomAkun.hpWali.label,
        petunjuk: '08xxxxxxxxxx',
        jenis: TextInputType.phone,
        batas: 20,
        validator: (v) => cekHpWali(v ?? '', wajib: false),
      ),
      const SizedBox(height: Jarak.s3),
      _teks(
        kunci: 'profil-wali-hubungan',
        controller: _hubunganWali,
        label: KolomAkun.hubunganWali.label,
        petunjuk: 'Contoh: Ibu, Ayah, Kakak',
        batas: Kontrak.batasWaliHubunganMaks,
        validator: (v) => cekHubunganWali(v ?? '', wajib: false),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final kelas = {...pilihanKelas, ?_kelas}.toList();
    final lengkap = widget.lengkap;
    return Form(
      key: _form,
      autovalidateMode: widget.validasiAwal ? AutovalidateMode.always : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _teks(kunci: 'profil-nama', controller: _nama, label: KolomAkun.nama.label, batas: Kontrak.batasNamaMaks, validator: (v) => cekNama(v ?? '')),
          const SizedBox(height: Jarak.s3),
          _teks(
            kunci: 'profil-sekolah',
            controller: _sekolah,
            label: KolomAkun.sekolah.label,
            petunjuk: 'Contoh: SMAN 1 Dukun',
            batas: Kontrak.batasSekolahMaks,
            validator: (v) => cekSekolah(v ?? ''),
          ),
          const SizedBox(height: Jarak.s3),
          DropdownButtonFormField<String>(
            key: const ValueKey('profil-kelas'),
            style: Theme.of(context).textTheme.bodyLarge,
            initialValue: _kelas,
            decoration: const InputDecoration(labelText: 'Kelas atau status'),
            // Pilihan terpanjang ("Alumni (lulus 2 tahun lalu)") tidak muat di layar sempit dengan huruf besar: di kolom
            // dipotong dengan elipsis, di daftar pilihan tetap utuh.
            isExpanded: true,
            selectedItemBuilder: (context) => [for (final k in kelas) Text(k, maxLines: 1, overflow: TextOverflow.ellipsis)],
            items: [for (final k in kelas) DropdownMenuItem(value: k, child: Text(k))],
            onChanged: (v) => setState(() => _kelas = v),
            validator: (v) => cekKelas(v ?? ''),
          ),
          const SizedBox(height: Jarak.s3),
          _teks(kunci: 'profil-kota', controller: _kota, label: KolomAkun.kota.label, petunjuk: 'Contoh: Gresik', batas: Kontrak.batasKotaMaks, validator: (v) => cekKota(v ?? '')),
          const SizedBox(height: Jarak.s3),
          _teks(
            kunci: 'profil-nohp',
            controller: _noHp,
            label: '${KolomAkun.noHp.label} (opsional)',
            petunjuk: '08xxxxxxxxxx',
            bantuan: lengkap ? 'Wajib untuk mendaftar program bimbel dan seminar.' : null,
            jenis: TextInputType.phone,
            batas: 20,
            validator: (v) => _opsional(v, cekNoHp),
          ),
          if (lengkap) ...[
            const SizedBox(height: Jarak.s3),
            _teks(
              kunci: 'profil-alamat',
              controller: _alamat,
              label: '${KolomAkun.alamat.label} (opsional)',
              bantuan: 'Minimal ${Kontrak.batasAlamatMin} karakter. Wajib untuk mendaftar program bimbel dan seminar.',
              batas: Kontrak.batasAlamatMaks,
              maksBaris: 4,
              validator: (v) => _opsional(v, cekAlamat),
            ),
          ],
          if (lengkap) ..._kolomLengkap(context),
          if (widget.mintaPersetujuan) ...[
            const SizedBox(height: Jarak.s3),
            FormField<bool>(
              validator: (_) => _setuju && _izinWali ? null : 'Centang kedua persetujuan untuk melanjutkan.',
              builder: (field) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Persetujuan dikelompokkan dalam satu kotak supaya terbaca sebagai satu langkah sebelum menyimpan.
                  Material(
                    color: Warna.tinta50,
                    shape: RoundedRectangleBorder(
                      borderRadius: Sudut.rSedang,
                      side: BorderSide(color: field.hasError ? Warna.salah : Warna.garis),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Jarak.s2, Jarak.s1, Jarak.s3, Jarak.s1),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            titleAlignment: ListTileTitleAlignment.top,
                            value: _setuju,
                            onChanged: (v) => setState(() => _setuju = v ?? false),
                            title: const Text(
                              'Saya setuju data ini digunakan Komunitas Kertas Kosong untuk keperluan bimbel, tryout, dan kegiatan '
                              'komunitas, sesuai kebijakan privasi.',
                            ),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            titleAlignment: ListTileTitleAlignment.top,
                            value: _izinWali,
                            onChanged: (v) => setState(() => _izinWali = v ?? false),
                            title: const Text('Saya berusia 18 tahun ke atas, atau orang tua/wali saya sudah mengizinkan.'),
                          ),
                          if (widget.urlPrivasi != null)
                            TextButton.icon(
                              onPressed: () => launchUrl(Uri.parse(widget.urlPrivasi!)),
                              icon: const Icon(Icons.open_in_new, size: 18),
                              label: const Text('Baca kebijakan privasi'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (field.hasError) ...[
                    const SizedBox(height: Jarak.s2),
                    Text(field.errorText!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.salah)),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: Jarak.s5),
          FilledButton(
            key: const ValueKey('tombol-simpan-profil'),
            onPressed: widget.sibuk ? null : _kirim,
            child: widget.sibuk
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(widget.tombol),
          ),
        ],
      ),
    );
  }
}
