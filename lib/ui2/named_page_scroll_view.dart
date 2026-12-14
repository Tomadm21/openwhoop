import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Vertical iPhone page with a name on the system's scroll view.
class NamedPageScrollView extends StatelessWidget {
  const NamedPageScrollView({
    super.key,
    required this.title,
    required this.slivers,
    required this.physics,
    this.semanticChildCount,
  });

  final String title;
  final List<Widget> slivers;
  final ScrollPhysics physics;
  final int? semanticChildCount;

  @override
  Widget build(BuildContext context) {
    final primary =
        PrimaryScrollController.shouldInherit(context, Axis.vertical)
        ? PrimaryScrollController.maybeOf(context)
        : null;
    final scrollable = _PageScrollable(
      controller: primary,
      physics: physics,
      regionTitle: title,
      semanticChildCount: semanticChildCount,
      viewportBuilder: (context, offset) =>
          Viewport(offset: offset, slivers: slivers),
    );
    return primary == null
        ? scrollable
        : PrimaryScrollController.none(child: scrollable);
  }
}

class _PageScrollable extends Scrollable {
  const _PageScrollable({
    required super.controller,
    required super.physics,
    required super.viewportBuilder,
    required super.semanticChildCount,
    required this.regionTitle,
  }) : super(excludeFromSemantics: true);

  final String regionTitle;

  @override
  ScrollableState createState() => _PageScrollableState();
}

class _PageScrollableState extends ScrollableState {
  @override
  Widget build(BuildContext context) {
    final page = widget as _PageScrollable;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) {
          context.findRenderObject()?.markNeedsSemanticsUpdate();
        }
        return false;
      },
      // Scrollable temporarily ignores pointer actions on its viewport during
      // motion. Keep system scroll actions outside that subtree, as Flutter does.
      child: _PageSemantics(
        position: position,
        title: page.regionTitle,
        textDirection: Directionality.of(context),
        count: page.semanticChildCount,
        child: super.build(context),
      ),
    );
  }
}

class _PageSemantics extends SingleChildRenderObjectWidget {
  const _PageSemantics({
    required this.position,
    required this.title,
    required this.textDirection,
    required this.count,
    required super.child,
  });

  final ScrollPosition position;
  final String title;
  final TextDirection textDirection;
  final int? count;

  @override
  _RenderPageSemantics createRenderObject(BuildContext context) =>
      _RenderPageSemantics(this);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPageSemantics renderObject,
  ) {
    renderObject.update(position, title, textDirection, count);
  }
}

class _RenderPageSemantics extends RenderProxyBox {
  _RenderPageSemantics(_PageSemantics page)
    : _position = page.position,
      _title = page.title,
      _textDirection = page.textDirection,
      _semanticChildCount = page.count;

  ScrollPosition _position;
  String _title;
  TextDirection _textDirection;
  int? _semanticChildCount;
  SemanticsNode? _scrollNode;

  void update(
    ScrollPosition position,
    String title,
    TextDirection direction,
    int? count,
  ) {
    if (_position == position &&
        _title == title &&
        _textDirection == direction &&
        _semanticChildCount == count) {
      return;
    }
    if (attached && _position != position) {
      _position.removeListener(markNeedsSemanticsUpdate);
      position.addListener(markNeedsSemanticsUpdate);
    }
    _position = position;
    _title = title;
    _textDirection = direction;
    _semanticChildCount = count;
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position.addListener(markNeedsSemanticsUpdate);
  }

  @override
  void detach() {
    _position.removeListener(markNeedsSemanticsUpdate);
    super.detach();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..explicitChildNodes = true;
    final position = _position;
    if (!position.haveDimensions) return;
    config
      ..hasImplicitScrolling = position.allowImplicitScrolling
      ..scrollPosition = position.pixels
      ..scrollExtentMax = position.maxScrollExtent
      ..scrollExtentMin = position.minScrollExtent
      ..scrollChildCount = _semanticChildCount;
    if (position.maxScrollExtent <= position.minScrollExtent) return;
    // On iOS the semantics tooltip contributes to accessibilityLabel without
    // introducing a separate VoiceOver focus stop for the entire viewport.
    config
      ..textDirection = _textDirection
      ..tooltip = _title;
    if (position.allowImplicitScrolling) {
      config.onScrollToOffset = (target) => position.jumpTo(target.dy);
    }
    if (!position.physics.shouldAcceptUserOffset(position)) return;
    final page = 0.8 * position.viewportDimension;
    if (position.extentAfter > 0) {
      config.onScrollUp = () => position.pointerScroll(page);
    }
    if (position.extentBefore > 0) {
      config.onScrollDown = () => position.pointerScroll(-page);
    }
  }

  @override
  void assembleSemanticsNode(
    SemanticsNode node,
    SemanticsConfiguration config,
    Iterable<SemanticsNode> children,
  ) {
    // The pinned navigation bar is a sibling of the scrolling content.
    final content = <SemanticsNode>[];
    final scroll = _scrollNode ??= SemanticsNode(showOnScreen: showOnScreen);
    final siblings = <SemanticsNode>[scroll];
    int? firstVisibleIndex;
    for (final child in children) {
      if (child.isTagged(RenderViewport.excludeFromScrolling)) {
        siblings.add(child);
      } else {
        content.add(child);
        if (!child.flagsCollection.isHidden) {
          firstVisibleIndex ??= child.indexInParent;
        }
      }
    }
    config.scrollIndex = firstVisibleIndex;
    scroll.rect = node.rect;
    node.updateWith(config: null, childrenInInversePaintOrder: siblings);
    scroll.updateWith(config: config, childrenInInversePaintOrder: content);
  }

  @override
  void clearSemantics() {
    super.clearSemantics();
    _scrollNode = null;
  }
}
