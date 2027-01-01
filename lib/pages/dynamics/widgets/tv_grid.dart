import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:material_ui/material_ui.dart';

/// Regular rows keep up/down on the same column, including clipped rows.
class TvDynamicGrid extends StatelessWidget {
  static const columns = 4;

  const TvDynamicGrid({
    super.key,
    required this.items,
    required this.itemBuilder,
    required this.onLoadMore,
  });

  final List<DynamicItemModel> items;
  final IndexedWidgetBuilder itemBuilder;
  final VoidCallback onLoadMore;

  static SliverGridDelegate delegate(BuildContext context, double width) {
    final tileWidth = (width - (columns - 1) * 14) / columns;
    final extraText = (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(
      0.0,
      double.infinity,
    );
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: TvDynamicGrid.columns,
      crossAxisSpacing: 14,
      mainAxisSpacing: 14,
      mainAxisExtent: tileWidth / 1.08 + extraText * 7,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Retain source indices for delete/block/unfold callbacks, but allocate no
    // grid slots to items hidden by a folded group.
    final indices = [
      for (var i = 0; i < items.length; i++)
        if (items[i].visible != false) i,
    ];
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) => SliverGrid(
          gridDelegate: delegate(context, constraints.crossAxisExtent),
          delegate: SliverChildBuilderDelegate(
            (context, slot) {
              final index = indices[slot];
              // The ordinary builder loads at the last source index. A
              // collapsed tail must also load the following page.
              if (slot == indices.length - 1 && index != items.length - 1) {
                onLoadMore();
              }
              return KeyedSubtree(
                key: ValueKey(items[index].idStr),
                child: itemBuilder(context, index),
              );
            },
            childCount: indices.length,
            findChildIndexCallback: (key) {
              final slot = indices.indexWhere(
                (i) => ValueKey(items[i].idStr) == key,
              );
              return slot < 0 ? null : slot;
            },
          ),
        ),
      ),
    );
  }
}
