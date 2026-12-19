import 'package:cloud_firestore/cloud_firestore.dart';

import '../model.dart' show Json;
import 'dasar.dart';

/// Isi yang diketik admin untuk satu orang di direktori Konsultasi Jurusan (tanpa foto dan jejak waktu).
class IsiAlumni {
  const IsiAlumni({
    this.nama = '',
    this.kampus = '',
    this.fakultas = '',
    this.jurusan = '',
    this.prodi = '',
    this.noWa = '',
    this.email = '',
    this.instagram = '',
    this.tiktok = '',
    this.label = '',
    this.konselor = false,
  });

  final String nama;
  final String kampus;
  final String fakultas;
  final String jurusan;
  final String prodi;

  /// Nomor WhatsApp bentuk `08...` (hasil `normalNoHp`), atau kosong. Semua kontak opsional (A-180).
  final String noWa;

  /// Email, atau kosong.
  final String email;

  /// Username Instagram tanpa `@`, huruf kecil, atau kosong.
  final String instagram;

  /// Username TikTok tanpa `@`, huruf kecil, atau kosong.
  final String tiktok;

  /// Ada setidaknya satu kontak.
  bool get adaKontak => noWa.isNotEmpty || email.isNotEmpty || instagram.isNotEmpty || tiktok.isNotEmpty;

  /// Teks bebas, mis. "Alumni Bimbel Ayo Kuliah 2024".
  final String label;

  /// Konselor jurusan tampil di bagian atas halaman Konsultasi Jurusan.
  final bool konselor;

  /// Kolom isi dokumen `alumni/{id}` (tanpa foto, persetujuan, dan waktu).
  Json keMap() => {
    'nama': nama,
    'kampus': kampus,
    'fakultas': fakultas,
    'jurusan': jurusan,
    'prodi': prodi,
    'noWa': noWa,
    'email': email,
    'instagram': instagram,
    'tiktok': tiktok,
    'label': label,
    'konselor': konselor,
  };

  @override
  bool operator ==(Object other) =>
      other is IsiAlumni &&
      other.nama == nama &&
      other.kampus == kampus &&
      other.fakultas == fakultas &&
      other.jurusan == jurusan &&
      other.prodi == prodi &&
      other.noWa == noWa &&
      other.email == email &&
      other.instagram == instagram &&
      other.tiktok == tiktok &&
      other.label == label &&
      other.konselor == konselor;

  @override
  int get hashCode => Object.hash(nama, kampus, fakultas, jurusan, prodi, noWa, email, instagram, tiktok, label, konselor);
}

/// Satu orang di direktori Konsultasi Jurusan (`alumni/{id}`, kontrak bagian 4.16). Dibaca anggota diterima program bimbel
/// yang mencentang `konsultasi`, ditulis admin. [fotoUrl] adalah URL unduhan bertoken dari [fotoPath].
class Alumni {
  const Alumni({
    required this.id,
    this.isi = const IsiAlumni(),
    this.fotoPath,
    this.fotoUrl,
    this.setuju,
    this.setujuOleh,
    this.dibuat,
    this.diperbarui,
    this.diperbaruiOleh,
  });

  final String id;
  final IsiAlumni isi;
  final String? fotoPath;
  final String? fotoUrl;

  /// Kapan admin mencentang persetujuan orang ini untuk ditampilkan.
  final DateTime? setuju;
  final String? setujuOleh;
  final DateTime? dibuat;
  final DateTime? diperbarui;
  final String? diperbaruiOleh;

  String get nama => isi.nama;
  String get kampus => isi.kampus;
  String get fakultas => isi.fakultas;
  String get jurusan => isi.jurusan;
  String get prodi => isi.prodi;
  String get noWa => isi.noWa;
  String get email => isi.email;
  String get instagram => isi.instagram;
  String get tiktok => isi.tiktok;
  String get label => isi.label;
  bool get konselor => isi.konselor;

  /// Foto ada bila jalur dan URL-nya sama-sama terisi.
  bool get berfoto => (fotoPath ?? '').isNotEmpty && (fotoUrl ?? '').isNotEmpty;

  factory Alumni.dariDok(DocumentSnapshot<Json> d) => Alumni.dariMap(d.id, d.data());

  /// Membaca dokumen secara lunak; tidak pernah melempar.
  factory Alumni.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return Alumni(
      id: id,
      isi: IsiAlumni(
        nama: teksDari(m['nama']),
        kampus: teksDari(m['kampus']),
        fakultas: teksDari(m['fakultas']),
        jurusan: teksDari(m['jurusan']),
        prodi: teksDari(m['prodi']),
        noWa: teksDari(m['noWa']),
        email: teksDari(m['email']),
        instagram: teksDari(m['instagram']),
        tiktok: teksDari(m['tiktok']),
        label: teksDari(m['label']),
        konselor: boolDari(m['konselor']),
      ),
      fotoPath: teksAtauNull(m['fotoPath']),
      fotoUrl: teksAtauNull(m['fotoUrl']),
      setuju: waktuDari(m['setuju']),
      setujuOleh: teksAtauNull(m['setujuOleh']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
      diperbaruiOleh: teksAtauNull(m['diperbaruiOleh']),
    );
  }
}

/// Foto yang sudah tersimpan di Storage: jalur `alumni/{id}/{berkas}` dan URL unduhannya.
class FotoAlumni {
  const FotoAlumni({required this.path, required this.url});

  final String path;
  final String url;

  @override
  bool operator ==(Object other) => other is FotoAlumni && other.path == path && other.url == url;

  @override
  int get hashCode => Object.hash(path, url);
}

/// Urutan tampil: nama tanpa membedakan huruf besar-kecil, lalu id supaya stabil.
List<Alumni> urutAlumni(List<Alumni> daftar) {
  final hasil = [...daftar];
  hasil.sort((a, b) {
    final n = a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
    return n != 0 ? n : a.id.compareTo(b.id);
  });
  return hasil;
}
