import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Exposes an embedded web document to route-scoped TV navigation.
class TvWebContent extends StatelessWidget {
  const TvWebContent({
    super.key,
    required this.onKey,
    required this.onMenu,
    required this.child,
  });

  final Future<bool> Function(LogicalKeyboardKey key) onKey;
  final VoidCallback onMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    child: child,
  );
}

/// Navigate existing DOM controls and scroll without changing document layout.
/// Returning false at the upper edge lets UP reach the app toolbar.
String tvWebKeyScript(LogicalKeyboardKey key) {
  final action = switch (key) {
    LogicalKeyboardKey.arrowUp => 'up',
    LogicalKeyboardKey.arrowDown => 'down',
    LogicalKeyboardKey.arrowLeft => 'left',
    LogicalKeyboardKey.arrowRight => 'right',
    _ => 'activate',
  };
  return """
(() => {
  const action = '$action';
  const active = document.activeElement;
  if (action === 'activate') {
    if (active && active !== document.body && active !== document.documentElement) active.click();
    return true;
  }
  const vertical = action === 'up' || action === 'down';
  const sign = action === 'down' || action === 'right' ? 1 : -1;
  const view = {width: innerWidth, height: innerHeight};
  const visible = r => r.width > 0 && r.height > 0 && r.bottom > 0 && r.right > 0 && r.top < view.height && r.left < view.width;
  const controls = Array.from(document.querySelectorAll('a[href],button,input,select,textarea,[tabindex]'))
    .filter(e => !e.disabled && e.tabIndex >= 0 && getComputedStyle(e).visibility !== 'hidden');
  const origin = active && controls.includes(active) ? active.getBoundingClientRect() : null;
  let next = null, cost = Infinity;
  for (const e of controls) {
    if (e === active) continue;
    const r = e.getBoundingClientRect();
    if (!visible(r)) continue;
    const along = origin ? sign * (vertical ? (r.top + r.bottom - origin.top - origin.bottom) / 2 : (r.left + r.right - origin.left - origin.right) / 2) : r.top + r.left / view.width;
    const across = origin ? Math.abs(vertical ? (r.left + r.right - origin.left - origin.right) / 2 : (r.top + r.bottom - origin.top - origin.bottom) / 2) : 0;
    if (along <= 1) continue;
    const score = along + across * 2;
    if (score < cost) { next = e; cost = score; }
  }
  if (next && (origin || action === 'down')) {
    if (active && active.dataset.piliTvOutline !== undefined) {
      active.style.outline = active.dataset.piliTvOutline;
      delete active.dataset.piliTvOutline;
    }
    next.dataset.piliTvOutline = next.style.outline;
    next.focus({preventScroll: true});
    next.style.outline = '3px solid #ff5791';
    return true;
  }
  if (!vertical) return true;
  // Some sites scroll an inner panel instead of the document.
  let panel = document.elementFromPoint(view.width / 2, view.height / 2);
  while (panel) {
    const style = getComputedStyle(panel);
    if (panel === document.scrollingElement || /auto|scroll/.test(style.overflowY)) {
      const before = panel.scrollTop;
      panel.scrollTop += sign * Math.max(80, view.height * .65);
      if (Math.abs(panel.scrollTop - before) > 1) return true;
    }
    panel = panel.parentElement;
  }
  return action !== 'up';
})()
""";
}
