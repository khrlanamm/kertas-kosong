import 'pilih_foto.dart';

/// Platform tanpa pemilih berkas bawaan (uji unit, aplikasi non-web).
Future<BerkasFoto?> pilihFotoPlatform() async => throw UnsupportedError('Memilih foto hanya tersedia di versi web.');
