import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:get/get_navigation/src/routes/default_route.dart'
    show GetPageRoute;

final RouteObserver<GetPageRoute> routeObserver = _PageRouteObserver();

class _PageRouteObserver extends RouteObserver<GetPageRoute> {
  final _coveredPages = Expando<GetPageRoute>();

  Route<dynamic>? _pageBelow(Route<dynamic>? previous) {
    if (previous is! PopupRoute) return previous;
    final page = _coveredPages[previous];
    return page != null && page.isActive ? page : previous;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final previous = _pageBelow(previousRoute);
    if (route is PopupRoute &&
        previous is GetPageRoute &&
        TvSettings.enabled.value) {
      _coveredPages[route] = previous;
    }
    super.didPush(route, previous);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, _pageBelow(previousRoute));
  }
}

mixin RouteAwareMixin<T extends StatefulWidget> on State<T>, RouteAware {
  @override
  void initState() {
    super.initState();
    routeObserver.subscribe(this, Get.routing.route as GetPageRoute);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }
}
