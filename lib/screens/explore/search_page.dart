import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../design/pf_ui.dart';
import '../../models/comic_model.dart';
import '../../providers/catalog_providers.dart';
import '../../services/catalog_service.dart';
import '../../services/preferences_service.dart';

/// Lọc realtime theo tên / tác giả (Studio) / thể loại, không phân biệt dấu và hoa thường.
List<SeriesItem> searchSeries(List<SeriesItem> all, String query) {
  final q = foldVietnamese(query.trim());
  if (q.isEmpty) return const [];
  return CatalogSections(all).byViews.where((s) {
    return foldVietnamese(s.title).contains(q) ||
        foldVietnamese(s.author).contains(q) ||
        s.genres.any((g) => foldVietnamese(g).contains(q));
  }).toList();
}

/// M3 — Tìm kiếm (push từ kính lúp ở Trang chủ).
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.loadCatalog, this.now});

  /// Nguồn dữ liệu (thay được trong test). Mặc định: tải mọi trang catalog công khai.
  final Future<List<SeriesItem>> Function()? loadCatalog;

  /// Mốc giờ cho nhãn UP/MỚI (test).
  final DateTime? now;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  List<SeriesItem>? _catalog;
  bool _hasError = false;
  String _query = '';
  List<String> _recent = PreferencesService.getRecentSearches();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _hasError = false);
    try {
      final items = await (widget.loadCatalog ?? () => loadWholeCatalog(CatalogService()))();
      if (mounted) setState(() => _catalog = items);
    } catch (e) {
      debugPrint('[Search Load Error] $e');
      if (mounted) setState(() => _hasError = true);
    }
  }

  Future<void> _remember(String query) async {
    if (query.trim().isEmpty) return;
    await PreferencesService.addRecentSearch(query);
    if (mounted) setState(() => _recent = PreferencesService.getRecentSearches());
  }

  Future<void> _forget(String query) async {
    await PreferencesService.removeRecentSearch(query);
    if (mounted) setState(() => _recent = PreferencesService.getRecentSearches());
  }

  void _useRecent(String query) {
    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    setState(() => _query = query);
    _remember(query);
  }

  void _clear() {
    _controller.clear();
    setState(() => _query = '');
    _focusNode.requestFocus();
  }

  void _open(SeriesItem s) {
    _remember(_query);
    context.push('/series/${s.id}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Scaffold(
      backgroundColor: c.surface,
      appBar: _SearchBar(
        controller: _controller,
        focusNode: _focusNode,
        onChanged: (v) => setState(() => _query = v),
        onSubmitted: _remember,
        onClear: _clear,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(PfSpace.screenMargin, PfSpace.lg, PfSpace.screenMargin, PfSpace.xxl),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: _body(context),
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    final catalog = _catalog;
    if (catalog == null) {
      return [
        _hasError
            ? PfMessageCard.loadError(onAction: _load)
            : const PfCard(
                child: Column(
                  children: [
                    PfSkeleton(height: 20),
                    SizedBox(height: PfSpace.md),
                    PfSkeleton(height: 120),
                  ],
                ),
              ),
      ];
    }
    final sections = CatalogSections(catalog, now: widget.now);
    if (_query.trim().isNotEmpty) return _results(context, catalog, sections);
    return [
      if (_recent.isNotEmpty) ...[
        PfSectionCard(
          title: 'Tìm gần đây',
          child: Wrap(
            spacing: PfSpace.sm,
            runSpacing: PfSpace.sm,
            children: [
              for (final q in _recent)
                _RecentChip(
                  key: ValueKey('recent-$q'),
                  label: q,
                  onTap: () => _useRecent(q),
                  onRemove: () => _forget(q),
                ),
            ],
          ),
        ),
        const SizedBox(height: PfSpace.cardGap),
      ],
      _TrendingCard(sections: sections, onOpen: _open),
    ];
  }

  List<Widget> _results(BuildContext context, List<SeriesItem> catalog, CatalogSections sections) {
    final c = context.pf;
    final results = searchSeries(catalog, _query);
    if (results.isEmpty) {
      return [
        PfMessageCard(
          icon: Icons.search_off_rounded,
          title: 'Không tìm thấy truyện phù hợp',
          message: 'Thử tên truyện, tác giả hoặc thể loại khác.',
          tone: PfTone.info,
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.only(left: PfSpace.xs, bottom: PfSpace.md),
        child: Text(
          '${results.length} kết quả',
          style: PfText.labelMd.copyWith(color: c.onSurfaceMeta, fontFeatures: PfText.tabular),
        ),
      ),
      PfDividedCard(
        children: [
          for (final s in results)
            PfSeriesRow(
              key: ValueKey('result-${s.id}'),
              title: s.title,
              imageUrl: s.coverUrl,
              tag: _tagFor(sections, s),
              meta: [if (s.author.isNotEmpty) s.author, if (s.genres.isNotEmpty) s.genres.first].join(' · '),
              detail: s.ratingCount > 0
                  ? PfRatingText(
                      rating: s.ratingAverage,
                      suffix: '${PfFormat.compact(s.views)} lượt xem · ${s.totalChapters} tập',
                      color: c.onSurfaceSecondary,
                    )
                  : Text(
                      '${PfFormat.compact(s.views)} lượt xem · ${s.totalChapters} tập',
                      style: PfText.labelMd.copyWith(color: c.onSurfaceSecondary, fontFeatures: PfText.tabular),
                    ),
              onTap: () => _open(s),
            ),
        ],
      ),
    ];
  }
}

Widget? _tagFor(CatalogSections sections, SeriesItem s) => sections.isNew(s)
    ? const PfTag.newTag()
    : sections.isUpdated(s)
    ? const PfTag.up()
    : null;

/// Thanh đầu: nút quay lại + ô tìm bo tròn có nút xóa.
class _SearchBar extends StatelessWidget implements PreferredSizeWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Material(
      color: c.surfaceContainer,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: PfSpace.sm),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.outline)),
          ),
          child: Row(
            children: [
              const PfBackButton(),
              const SizedBox(width: PfSpace.xs),
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) => TextField(
                    key: const ValueKey('search-field'),
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                    style: PfText.bodyMd.copyWith(color: c.onSurface),
                    decoration: InputDecoration(
                      hintText: 'Tìm truyện, tác giả…',
                      hintStyle: PfText.bodyMd.copyWith(color: c.onSurfaceMeta),
                      isDense: true,
                      filled: true,
                      fillColor: c.surfaceContainerLow,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      prefixIcon: Icon(Icons.search_rounded, size: 20, color: c.onSurfaceMeta),
                      suffixIcon: value.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Xóa từ khóa',
                              icon: Icon(Icons.close_rounded, size: 18, color: c.onSurfaceMeta),
                              onPressed: onClear,
                            ),
                      border: OutlineInputBorder(
                        borderRadius: PfRadius.pill,
                        borderSide: BorderSide(color: c.outline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: PfRadius.pill,
                        borderSide: BorderSide(color: c.outline),
                      ),
                      focusedBorder: const OutlineInputBorder(
                        borderRadius: PfRadius.pill,
                        borderSide: BorderSide(color: PfColors.accent),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentChip extends StatelessWidget {
  const _RecentChip({super.key, required this.label, required this.onTap, required this.onRemove});

  final String label;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    return Material(
      color: c.surfaceContainerLow,
      shape: StadiumBorder(side: BorderSide(color: c.outline)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.only(left: PfSpace.lg, right: PfSpace.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: PfText.labelMd.copyWith(color: c.onSurfaceSecondary)),
                IconButton(
                  tooltip: 'Xóa $label',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 16, color: c.onSurfaceMeta),
                  onPressed: onRemove,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Thịnh hành: 8 bộ đọc nhiều nhất, top 3 số màu xanh.
class _TrendingCard extends StatelessWidget {
  const _TrendingCard({required this.sections, required this.onOpen});

  final CatalogSections sections;
  final ValueChanged<SeriesItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.pf;
    final top = sections.byViews.take(8).toList();
    return PfSectionCard(
      title: 'Thịnh hành',
      child: top.isEmpty
          ? Text('Chưa có truyện nào được phát hành.', style: PfText.bodySm.copyWith(color: c.onSurfaceMeta))
          : Column(
              children: [
                for (var i = 0; i < top.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.outline),
                  InkWell(
                    key: ValueKey('trending-${top[i].id}'),
                    onTap: () => onOpen(top[i]),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: PfSpace.sm),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '${i + 1}',
                                style: PfText.titleMd.copyWith(
                                  color: i < 3 ? c.primary : c.onSurfaceMeta,
                                  fontFeatures: PfText.tabular,
                                ),
                              ),
                            ),
                            const SizedBox(width: PfSpace.sm),
                            Expanded(
                              child: Text(
                                top[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: PfText.bodyMd.copyWith(color: c.onSurface),
                              ),
                            ),
                            ?_tagFor(sections, top[i]),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

const _vnFrom = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _vnTo = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

/// Chữ thường, bỏ dấu tiếng Việt — để gõ "kiem" vẫn tìm ra "Kiếm".
String foldVietnamese(String input) {
  final lower = input.toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = _vnFrom.indexOf(ch);
    out.write(i >= 0 ? _vnTo[i] : ch);
  }
  return out.toString();
}
