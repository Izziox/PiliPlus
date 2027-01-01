import 'package:material_ui/material_ui.dart';

/// One browsing stop for a card, with secondary actions on the menu key.
/// Its children can still handle touch input without entering D-pad traversal.
class TvCard extends StatelessWidget {
  const TvCard({
    super.key,
    required this.onActivate,
    required this.onMenu,
    required this.child,
  });

  final VoidCallback onActivate;
  final VoidCallback onMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onActivate,
    onLongPress: onMenu,
    child: child,
  );
}
