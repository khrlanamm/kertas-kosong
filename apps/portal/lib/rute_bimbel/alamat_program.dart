/// Alamat tetap (slug) untuk program yang tautannya dibagikan luas, supaya tautan pendaftaran tidak memuat id dokumen acak.
/// Daftar ini dipasang sekali per tahun lewat kode (keputusan pemilik 2026-12-19, A-184): tidak ada pengaturan di editor
/// admin. Tautan lama dengan id dokumen tetap berlaku. Slug hanya huruf kecil, angka, dan tanda hubung, dan tidak boleh sama
/// dengan id program mana pun.
const Map<String, String> alamatProgram = {
  'seminar-ayo-kuliah-2027': 'Zb028h0RMUeRy92mMq61',
  'bimbel-ayo-kuliah-2027': 'x5cogOckntpq5ue0jZ7R',
};

final Map<String, String> _alamatDariId = {for (final e in alamatProgram.entries) e.value: e.key};

/// Id program dari komponen alamat `/program/<x>`: slug yang dikenal diganti id-nya, selain itu dipakai apa adanya.
String idProgramDariAlamat(String alamat) => alamatProgram[alamat] ?? alamat;

/// Komponen alamat untuk program [id]: slug bila punya, selain itu id-nya sendiri.
String alamatProgramDariId(String id) => _alamatDariId[id] ?? id;
