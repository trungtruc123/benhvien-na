import 'package:flutter/material.dart';

import '../models/hospital_map.dart';
import 'theme.dart';
import 'widgets/panels.dart';

/// Màn hình tìm khoa phòng: gõ không dấu cũng được, lọc theo nhóm dịch vụ.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.map, this.title = 'Tìm khoa phòng', this.includeConnectors = false});
  final HospitalMap map;
  final String title;
  final bool includeConnectors;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _q = TextEditingController();
  String? _cat;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<Room> get _results {
    final q = foldVi(_q.text.trim());
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    return widget.map.rooms.where((r) {
      if (!widget.includeConnectors && r.isConnector) return false;
      if (_cat != null && r.category != _cat) return false;
      if (words.isEmpty) return true;
      final hay = foldVi('${r.name} ${r.short} ${r.keywords} ${categoryOf(r.category).label} tang ${r.floor}');
      return words.every(hay.contains);
    }).toList()
      ..sort((a, b) => a.floor != b.floor ? a.floor.compareTo(b.floor) : a.name.compareTo(b.name));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final res = _results;
    final cats = widget.map.rooms
        .where((r) => widget.includeConnectors || !r.isConnector)
        .map((r) => r.category)
        .toSet()
        .toList();
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
            child: Row(children: [
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded)),
              Text(widget.title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: TextField(
              controller: _q,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                if (res.isNotEmpty) Navigator.pop(context, res.first);
              },
              style: t.titleMedium,
              decoration: InputDecoration(
                hintText: 'VD: xét nghiệm, khoa nhi, x quang…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _q.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () => setState(_q.clear),
                        icon: const Icon(Icons.close_rounded),
                      ),
                filled: true,
                fillColor: cs.surface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final c in cats)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      avatar: Icon(categoryOf(c).icon, size: 18, color: categoryOf(c).color),
                      label: Text(categoryOf(c).label),
                      selected: _cat == c,
                      onSelected: (v) => setState(() => _cat = v ? c : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: res.isEmpty
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.search_off_rounded, size: 56, color: cs.outline),
                      const SizedBox(height: 8),
                      Text('Không tìm thấy “${_q.text}”', style: t.titleMedium),
                      const SizedBox(height: 4),
                      Text('Thử gõ tên ngắn hơn, hoặc hỏi quầy Tiếp đón.', style: t.bodyMedium),
                    ]),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    itemCount: res.length,
                    itemBuilder: (context, i) {
                      final r = res[i];
                      final header = i == 0 || res[i - 1].floor != r.floor;
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (header)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                            child: Text('TẦNG ${r.floor}',
                                style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
                          ),
                        Card(
                          elevation: 0,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            leading: RoomAvatar(room: r, size: 46),
                            title: Text(r.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            subtitle: Text('${categoryOf(r.category).label} · Tầng ${r.floor}'),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.pop(context, r),
                          ),
                        ),
                      ]);
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
