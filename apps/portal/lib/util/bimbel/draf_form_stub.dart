/// Platform tanpa penyimpanan browser (uji unit, aplikasi non-web): draf tidak disimpan. Tidak pernah melempar.
String? bacaDrafPlatform(String kunci) => null;

void tulisDrafPlatform(String kunci, String nilai) {}

void hapusDrafPlatform(String kunci) {}

void hapusDrafBerawalanPlatform(String awalan) {}

List<String> kunciDrafBerawalanPlatform(String awalan) => const [];
