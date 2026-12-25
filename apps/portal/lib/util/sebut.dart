/// Rangkai [isi] menjadi "A", "A dan C", atau "A, C, dan D".
String sebutDaftar(List<String> isi) => switch (isi) {
  [] => '',
  [final satu] => satu,
  [final satu, final dua] => '$satu dan $dua',
  [...final awal, final akhir] => '${awal.join(', ')}, dan $akhir',
};
