import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart'
    show CupertinoActionSheet, CupertinoActionSheetAction, CupertinoLocalizations, showCupertinoModalPopup;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The guided tour paints its own highlights. Text-entry sheets can also opt
/// out of embedded UIKit views to keep their scrolling fields and actions on
/// one Flutter surface as the keyboard moves.
class SystemControls extends InheritedWidget {
  const SystemControls({
    super.key,
    required this.allowPlatformViews,
    required super.child,
  });
  final bool allowPlatformViews;

  static bool enabled(BuildContext context) =>
      !kIsWeb &&
      Platform.isIOS &&
      (context
              .dependOnInheritedWidgetOfExactType<SystemControls>()
              ?.allowPlatformViews ??
          true);

  @override
  bool updateShouldNotify(SystemControls oldWidget) =>
      allowPlatformViews != oldWidget.allowPlatformViews;
}

class SystemControl extends StatefulWidget {
  const SystemControl.tabs({
    super.key,
    required this.titles,
    required this.symbols,
    required this.index,
    required this.onActivate,
  }) : kind = 'tabs',
       initial = null,
       caption = null,
       tint = null,
       monochrome = false,
       soft = false,
       busy = false;

  const SystemControl.segments({
    super.key,
    required this.titles,
    required this.index,
    required this.onActivate,
  }) : kind = 'segments',
       symbols = const [],
       initial = null,
       caption = null,
       tint = null,
       monochrome = false,
       soft = false,
       busy = false;

  const SystemControl.menu({
    super.key,
    required this.titles,
    required this.index,
    required this.onActivate,
  }) : kind = 'menu',
       symbols = const [],
       initial = null,
       caption = null,
       tint = null,
       monochrome = false,
       soft = false,
       busy = false;

  SystemControl.action({
    super.key,
    required String label,
    String? symbol,
    required this.tint,
    this.monochrome = false,
    required this.busy,
    required this.soft,
    required VoidCallback? onTap,
  }) : kind = 'action',
       titles = [label],
       symbols = [?symbol],
       initial = null,
       caption = null,
       index = null,
       onActivate = onTap == null ? null : ((_) => onTap());

  SystemControl.button({
    super.key,
    required String label,
    required String symbol,
    this.initial,
    this.caption,
    required VoidCallback onTap,
  }) : kind = 'button',
       titles = [label],
       symbols = [symbol],
       index = null,
       tint = null,
       monochrome = false,
       soft = false,
       busy = false,
       onActivate = ((_) => onTap());

  final String kind;
  final List<String> titles, symbols;
  final int? index;
  final String? initial, caption;
  final Color? tint;
  final bool soft, busy, monochrome;
  final ValueChanged<int?>? onActivate;

  @override
  State<SystemControl> createState() => _SystemControlState();
}

class _SystemControlState extends State<SystemControl> {
  MethodChannel? _channel;
  bool _dark = false;
  bool _routeTabTaps = false;

  Map<String, Object?> get _parameters => {
    'kind': widget.kind,
    'enabled': widget.onActivate != null,
    'tint': widget.tint?.toARGB32(),
    'soft': widget.soft,
    if (widget.monochrome) 'monochrome': true,
    'busy': widget.busy,
    'titles': widget.titles,
    'symbols': widget.symbols,
    'index': widget.index,
    'initial': widget.initial,
    'caption': widget.caption,
    'dark': _dark,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark != _dark) {
      _dark = dark;
      _update();
    }
  }

  @override
  void didUpdateWidget(SystemControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.onActivate == null) != (widget.onActivate == null) ||
        oldWidget.tint != widget.tint ||
        oldWidget.soft != widget.soft ||
        oldWidget.monochrome != widget.monochrome ||
        oldWidget.busy != widget.busy ||
        oldWidget.index != widget.index ||
        oldWidget.initial != widget.initial ||
        oldWidget.caption != widget.caption ||
        !listEquals(oldWidget.titles, widget.titles) ||
        !listEquals(oldWidget.symbols, widget.symbols)) {
      _update();
    }
  }

  void _update() {
    _channel?.invokeMethod<void>('update', _parameters);
  }

  Future<void> _created(int id) async {
    _channel?.setMethodCallHandler(null);
    final channel = _channel = MethodChannel('openstrap/system_control/$id');
    channel.setMethodCallHandler((call) async {
      if (mounted && call.method == 'activate') {
        widget.onActivate?.call(call.arguments as int?);
      }
    });
    // Locale or selection may have changed during asynchronous view creation.
    _update();
    if (widget.kind == 'tabs') {
      final routed = await channel.invokeMethod<bool>('routesTabTaps') ?? false;
      if (!mounted || !identical(channel, _channel)) return;
      if (routed != _routeTabTaps) setState(() => _routeTabTaps = routed);
      if (routed) {
        await WidgetsBinding.instance.endOfFrame;
        if (mounted && identical(channel, _channel)) {
          await channel.invokeMethod<void>('showTabs');
        }
      }
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _showTabChoices() async {
    final titles = widget.titles;
    final current = widget.index;
    final chosen = await showCupertinoModalPopup<int>(
      context: context,
      semanticsDismissible: true,
      builder: (context) => CupertinoActionSheet(
        actions: [
          for (final (index, title) in titles.indexed)
            CupertinoActionSheetAction(
              isDefaultAction: index == current,
              onPressed: () => Navigator.pop(context, index),
              child: Semantics(
                selected: index == current,
                child: Text(title),
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: Text(CupertinoLocalizations.of(context).cancelButtonLabel),
        ),
      ),
    );
    if (mounted && chosen != null) widget.onActivate?.call(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final control = UiKitView(
      key: ValueKey(widget.kind),
      viewType: 'openstrap/system_control',
      gestureRecognizers: widget.kind == 'tabs' && !_routeTabTaps
          ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
      creationParams: _parameters,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: _created,
    );
    if (widget.kind != 'tabs') return control;
    return Stack(
      fit: StackFit.expand,
      children: [
        control,
        // Both views participate in hit testing. Flutter can deliver a short
        // tap even when UIKit's delayed gesture recognizer misses touch-up.
        // A hold opens readable titles on the same surface that wins the tap.
        if (_routeTabTaps)
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onLongPress: _showTabChoices,
            onTapUp: (details) {
              final point = details.localPosition;
              _channel?.invokeMethod<void>('tapTab', [point.dx, point.dy]);
            },
          ),
      ],
    );
  }
}
