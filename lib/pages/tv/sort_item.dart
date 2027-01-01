import 'package:PiliPlus/pages/tv/card.dart';
import 'package:material_ui/material_ui.dart';

class TvSortHint extends StatelessWidget {
  const TvSortHint({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Text('确定或菜单键选择移动位置；保存排序后生效，返回取消。'),
  );
}

/// Reuse each page's local reorder callback, including its server sort format.
/// Closing the movement menu never writes an order or invokes the content.
class TvSortItem extends StatelessWidget {
  const TvSortItem({
    super.key,
    required this.title,
    required this.index,
    required this.count,
    this.minIndex = 0,
    required this.onMove,
    required this.child,
  });

  final String title;
  final int index;
  final int count;
  final int minIndex;
  final void Function(int oldIndex, int newIndex) onMove;
  final Widget child;

  Future<void> _showMoves(BuildContext context) async {
    final movable = index >= minIndex;
    final target = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('移动：$title'),
        children: [
          if (!movable)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('默认收藏夹位置固定'),
            )
          else if (count - minIndex <= 1)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('没有可移动的位置'),
            ),
          if (movable && index > minIndex) ...[
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, index - 1),
              child: const Text('上移一位'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, minIndex),
              child: const Text('移到顶部'),
            ),
          ],
          if (movable && index < count - 1) ...[
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, index + 1),
              child: const Text('下移一位'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, count - 1),
              child: const Text('移到底部'),
            ),
          ],
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (context.mounted && target != null && target != index) {
      onMove(index, target);
    }
  }

  @override
  Widget build(BuildContext context) => TvCard(
    onActivate: () => _showMoves(context),
    onMenu: () => _showMoves(context),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 84),
      child: Row(
        children: [
          Expanded(child: child),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Icon(
              index < minIndex ? Icons.lock_outline : Icons.unfold_more,
            ),
          ),
        ],
      ),
    ),
  );
}
