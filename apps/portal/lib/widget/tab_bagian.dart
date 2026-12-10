import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Satu tab [TabBagian]. [id] membentuk Key tab (`'tab-$awalanKunci-$id'`); [lencana] tampil di kanan label (mis. jumlah
/// galat atau ikon peringatan).
class ItemTabBagian {
  const ItemTabBagian({required this.id, required this.label, this.lencana});

  final String id;
  final String label;
  final Widget? lencana;
}

/// Deretan tab untuk bagian di dalam satu halaman (mis. peran di langkah Pendaftaran). Hanya bilah tabnya: isi bagian
/// dibangun pemanggil menurut [terpilih], jadi semua keadaan isian tetap di induk. Pola sama dengan tab kelas di halaman
/// peringkat: bisa digulir mendatar dan rata kiri.
///
/// [padaPilih] hanya dipanggil saat pengguna memilih tab; [terpilih] yang berubah dari luar (mis. tautan dari panel
/// kesiapan) menggeser tab tanpa memanggil [padaPilih].
class TabBagian extends StatefulWidget {
  const TabBagian({super.key, required this.tab, required this.terpilih, required this.padaPilih, this.awalanKunci = 'bagian'});

  final List<ItemTabBagian> tab;
  final int terpilih;
  final ValueChanged<int> padaPilih;
  final String awalanKunci;

  @override
  State<TabBagian> createState() => _TabBagianState();
}

class _TabBagianState extends State<TabBagian> with TickerProviderStateMixin {
  late TabController _c;

  int get _awal => widget.terpilih.clamp(0, widget.tab.length - 1).toInt();

  TabController _buat() => TabController(length: widget.tab.length, vsync: this, initialIndex: _awal)..addListener(_dengar);

  void _dengar() {
    if (_c.indexIsChanging || _c.index == widget.terpilih) return;
    widget.padaPilih(_c.index);
  }

  @override
  void initState() {
    super.initState();
    _c = _buat();
  }

  @override
  void didUpdateWidget(TabBagian lama) {
    super.didUpdateWidget(lama);
    if (lama.tab.length != widget.tab.length) {
      _c.dispose();
      _c = _buat();
    } else if (_c.index != _awal) {
      _c.animateTo(_awal);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TabBar(
    controller: _c,
    isScrollable: true,
    tabAlignment: TabAlignment.start,
    tabs: [
      for (final t in widget.tab)
        Tab(
          key: ValueKey('tab-${widget.awalanKunci}-${t.id}'),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t.label),
              if (t.lencana != null) ...[const SizedBox(width: Jarak.s2), t.lencana!],
            ],
          ),
        ),
    ],
  );
}
