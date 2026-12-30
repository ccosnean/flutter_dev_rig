import 'dart:async';

import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dev_rig_sheet.dart';
import 'dev_rig_theme.dart';
import 'dev_rig_tool.dart';
import 'global_trigger.dart';
import 'tools_page.dart';

/// Shows Dev Rig above [child]. It brings its own navigator, so it doesn't
/// depend on the app's router and never touches its routes, title or URL.
class DevRigHost extends StatefulWidget {
  const DevRigHost({
    required this.tools,
    required this.triggers,
    required this.child,
    super.key,
  });

  final List<DevRigTool> Function() tools;
  final List<GlobalTrigger> Function() triggers;
  final Widget child;

  static DevRigHostState? get current => _current;
  static DevRigHostState? _current;

  @override
  State<DevRigHost> createState() => DevRigHostState();
}

class DevRigHostState extends State<DevRigHost>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _app = GlobalKey();
  final _navigator = GlobalKey<NavigatorState>();
  final _heldRoutes = <ModalRoute<Object?>>[];
  final _hold = _HoldRoute();
  late final AnimationController _position;
  late final List<GlobalTrigger> _triggers;
  var _isOpen = false;

  /// Also true while the sheet moves away.
  var _isVisible = false;

  bool get isOpen => _isOpen;

  @override
  void initState() {
    super.initState();
    DevRigHost._current = this;
    _position = AnimationController(vsync: this);
    // Registered before the app's own observers, so back reaches Dev Rig first.
    WidgetsBinding.instance.addObserver(this);
    _triggers = widget.triggers();
    for (final trigger in _triggers) {
      trigger.start(open);
    }
  }

  @override
  void dispose() {
    for (final trigger in _triggers) {
      trigger.stop();
    }
    _releaseAppRoutes();
    WidgetsBinding.instance.removeObserver(this);
    _hold.canPopNotifier.dispose();
    _position.dispose();
    if (DevRigHost._current == this) DevRigHost._current = null;
    super.dispose();
  }

  void open() {
    if (!mounted || _isOpen) return;
    _holdAppRoutes();
    SystemNavigator.setFrameworkHandlesBack(true);
    setState(() => _isOpen = _isVisible = true);
    _slideUp();
  }

  void _slideUp() => unawaited(
    _position.animateTo(
      1,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    ),
  );

  void close() {
    if (!mounted || !_isOpen) return;
    _releaseAppRoutes();
    // The app can be used right away.
    setState(() => _isOpen = false);
    unawaited(
      _position
          .animateBack(
            0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          )
          // Not called if it's opened again on the way.
          .then((_) => setState(() => _isVisible = false)),
    );
  }

  @override
  Future<bool> didPopRoute() async {
    if (!_isOpen) return false;
    final popped = await _navigator.currentState?.maybePop() ?? false;
    if (!popped) close();
    return true;
  }

  /// Android's predictive back goes to every route that accepts it, including
  /// the app's page underneath, so those pages refuse to pop while covered.
  void _holdAppRoutes() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    void visit(Element element) {
      if (element case StatefulElement(:final NavigatorState state)) {
        // Reads the current route; returning true pops nothing.
        state.popUntil((route) {
          if (route is ModalRoute<Object?>) _heldRoutes.add(route);
          return true;
        });
      }
      element.visitChildren(visit);
    }

    _app.currentContext?.visitChildElements(visit);
    for (final route in _heldRoutes) {
      route.registerPopEntry(_hold);
    }
  }

  void _releaseAppRoutes() {
    for (final route in _heldRoutes) {
      if (route.isActive) route.unregisterPopEntry(_hold);
    }
    _heldRoutes.clear();
  }

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        excluding: _isOpen,
        child: ExcludeFocus(
          excluding: _isOpen,
          child: KeyedSubtree(key: _app, child: widget.child),
        ),
      ),
      if (_isVisible) _buildDevRig(context),
    ],
  );

  // A MaterialApp here would replace the app's title and report routes to the
  // browser, so this assembles only the parts the tools need.
  Widget _buildDevRig(BuildContext context) => Localizations(
    locale: const Locale('en', 'US'),
    delegates: const [
      DefaultMaterialLocalizations.delegate,
      DefaultCupertinoLocalizations.delegate,
      DefaultWidgetsLocalizations.delegate,
    ],
    child: Theme(
      data: MediaQuery.platformBrightnessOf(context) == Brightness.dark
          ? DevRigTheme.dark()
          : DevRigTheme.light(),
      child: DevRigSheet(
        position: _position,
        isOpen: _isOpen,
        isPage: () => _topRoute is! PopupRoute<Object?>,
        onOpen: _slideUp,
        onClose: close,
        child: _buildPages(),
      ),
    ),
  );

  Route<Object?>? get _topRoute {
    Route<Object?>? top;
    // Reads the current route; returning true pops nothing.
    _navigator.currentState?.popUntil((route) {
      top = route;
      return true;
    });
    return top;
  }

  Widget _buildPages() => ExcludeFocus(
    excluding: !_isOpen,
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: DefaultTextEditingShortcuts(
        child: Actions(
          actions: WidgetsApp.defaultActions,
          child: TapRegionSurface(
            child: ScaffoldMessenger(
              child: NotificationListener<NavigationNotification>(
                onNotification: (_) {
                  SystemNavigator.setFrameworkHandlesBack(true);
                  return true;
                },
                child: HeroControllerScope.none(
                  child: Navigator(
                    key: _navigator,
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                      builder: (_) =>
                          ToolsPage(tools: widget.tools(), onClose: close),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _HoldRoute implements PopEntry<Object?> {
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(false);

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {}

  @override
  void onPopInvoked(bool didPop) {}
}
