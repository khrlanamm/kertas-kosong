import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../tema.dart';

typedef DataProfil = ({String nama, String sekolah, String kelas, String kota, String noHp});

const pilihanKelas = ['Kelas XII', 'Kelas XI', 'Kelas X', 'Alumni (lulus 1 tahun lalu)', 'Alumni (lulus 2 tahun lalu)', 'Lainnya'];

class FormProfil extends StatefulWidget {
  const FormProfil({
    super.key,
    this.nama = '',
    this.sekolah = '',
    this.kelas = '',
    this.kota = '',
    this.noHp = '',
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
  late String? _kelas = widget.kelas.isEmpty ? null : widget.kelas;
  bool _setuju = false;
  bool _izinWali = false;

  @override
  void dispose() {
    for (final c in [_nama, _sekolah, _kota, _noHp]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _wajib(String? v, String label) => (v == null || v.trim().isEmpty) ? '$label wajib diisi.' : null;

  Future<void> _kirim() async {
    if (!_form.currentState!.validate()) return;
    await widget.onSimpan((
      nama: _nama.text.trim(),
      sekolah: _sekolah.text.trim(),
      kelas: _kelas ?? '',
      kota: _kota.text.trim(),
      noHp: _noHp.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final kelas = {...pilihanKelas, ?_kelas}.toList();
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nama,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Nama lengkap', counterText: ''),
            validator: (v) => _wajib(v, 'Nama'),
          ),
          const SizedBox(height: Jarak.s3),
          TextFormField(
            controller: _sekolah,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'Asal sekolah', hintText: 'Contoh: SMAN 1 Dukun', counterText: ''),
            validator: (v) => _wajib(v, 'Asal sekolah'),
          ),
          const SizedBox(height: Jarak.s3),
          DropdownButtonFormField<String>(
            style: Theme.of(context).textTheme.bodyLarge,
            initialValue: _kelas,
            decoration: const InputDecoration(labelText: 'Kelas atau status'),
            // Pilihan terpanjang ("Alumni (lulus 2 tahun lalu)") tidak muat di layar sempit dengan huruf besar: di kolom
            // dipotong dengan elipsis, di daftar pilihan tetap utuh.
            isExpanded: true,
            selectedItemBuilder: (context) => [for (final k in kelas) Text(k, maxLines: 1, overflow: TextOverflow.ellipsis)],
            items: [for (final k in kelas) DropdownMenuItem(value: k, child: Text(k))],
            onChanged: (v) => setState(() => _kelas = v),
            validator: (v) => v == null ? 'Pilih kelas atau status.' : null,
          ),
          const SizedBox(height: Jarak.s3),
          TextFormField(
            controller: _kota,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Kota/kabupaten', hintText: 'Contoh: Gresik', counterText: ''),
            validator: (v) => _wajib(v, 'Kota/kabupaten'),
          ),
          const SizedBox(height: Jarak.s3),
          TextFormField(
            controller: _noHp,
            maxLength: 20,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Nomor WhatsApp (opsional)', hintText: '08xxxxxxxxxx', counterText: ''),
            validator: (v) =>
                (v != null && v.trim().isNotEmpty && !RegExp(r'^[0-9+ -]{8,20}$').hasMatch(v.trim())) ? 'Nomor tidak valid.' : null,
          ),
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
