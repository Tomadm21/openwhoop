import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openstrap_edge/ui2/named_page_scroll_view.dart';

Iterable<SemanticsNode> nodes(SemanticsNode root) sync* {
  yield root;
  for (final child in root.debugListChildrenInOrder(
    DebugSemanticsDumpOrder.traversalOrder,
  )) {
    yield* nodes(child);
  }
}

void main() {
  for (final named in [false, true]) {
    testWidgets(
      'iOS scroll actions and content survive the named viewport: $named',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(402, 936);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPhysicalSize);
        var tapped = '';
        var count = 50;
        var title = 'Training';
        late StateSetter rebuild;
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('de'),
            supportedLocales: const [Locale('de')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 375,
                  height: 667,
                  child: PrimaryScrollController(
                    controller: controller,
                    child: StatefulBuilder(
                      builder: (context, setState) {
                        rebuild = setState;
                        const physics = BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        );
                        final slivers = [
                          CupertinoSliverNavigationBar(
                            largeTitle: Text(title),
                            transitionBetweenRoutes: false,
                            trailing: TextButton(
                              onPressed: () => tapped = 'Profil',
                              child: const Text('Profil'),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.all(12),
                            sliver: SliverList.list(
                              children: [
                                for (var i = 0; i < count; i++)
                                  SizedBox(
                                    height: 62,
                                    child: Row(
                                      children: [
                                        TextButton(
                                          onPressed: () => tapped = 'Start $i',
                                          child: Text('Start $i'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              tapped = 'Details $i',
                                          child: Text('Details $i'),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ];
                        return named
                            ? NamedPageScrollView(
                                title: title,
                                slivers: slivers,
                                physics: physics,
                                semanticChildCount: count,
                              )
                            : CustomScrollView(
                                slivers: slivers,
                                physics: physics,
                                semanticChildCount: count,
                              );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final owner = t.binding.renderViews.single.owner!.semanticsOwner!;
        Iterable<SemanticsNode> all() => nodes(owner.rootSemanticsNode!);
        SemanticsNode scroller() =>
            all().singleWhere((n) => n.flagsCollection.hasImplicitScrolling);
        SemanticsNode action(String label) => all().singleWhere(
          (n) => n.label == label && !n.flagsCollection.isHidden,
        );
        final scrollId = scroller().id;
        Future<void> jump(double y) async {
          owner.performAction(
            scroller().id,
            SemanticsAction.scrollToOffset,
            Float64List.fromList([0, y]),
          );
          await t.pumpAndSettle();
          expect(controller.offset, closeTo(y, 0.1));
          expect(scroller().id, scrollId);
          expect(scroller().getSemanticsData().scrollPosition, closeTo(y, 0.1));
        }

        final initial = scroller().getSemanticsData();
        expect(scroller().rect.size, const Size(375, 667));
        expect(initial.scrollIndex, 0);
        expect(initial.scrollChildCount, count);
        expect(initial.tooltip, named ? title : '');
        expect(initial.scrollExtentMin, 0);
        expect(initial.scrollExtentMax, greaterThan(2000));
        expect(initial.hasAction(SemanticsAction.scrollUp), isTrue);
        expect(initial.hasAction(SemanticsAction.scrollDown), isFalse);
        final clip = t.renderObject<RenderViewport>(
          find.byWidgetPredicate((w) => w is Viewport),
        );
        expect(clip.clipBehavior, Clip.hardEdge);
        expect(all().any((n) => n.label == 'Start 49'), isFalse);
        for (final label in ['Start 0', 'Details 0']) {
          final node = action(label);
          expect(nodes(scroller()).contains(node), isTrue);
          expect(node.isMergedIntoParent, isFalse);
          owner.performAction(node.id, SemanticsAction.tap);
          expect(tapped, label);
        }
        final animating = controller.animateTo(
          500,
          duration: const Duration(milliseconds: 600),
          curve: Curves.linear,
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(controller.position.isScrollingNotifier.value, isTrue);
        expect(
          scroller().getSemanticsData().hasAction(
            SemanticsAction.scrollToOffset,
          ),
          isTrue,
          reason: 'Assistive scrolling remains available during motion',
        );
        await jump(310);
        await animating;
        await t.dragFrom(const Offset(170, 920), const Offset(0, -180));
        await t.pumpAndSettle();
        expect(
          controller.offset,
          310,
          reason: 'Touches outside the clip cannot scroll the page',
        );
        await jump(620);
        expect(scroller().getSemanticsData().scrollIndex, greaterThan(0));
        expect(
          scroller().getSemanticsData().hasAction(SemanticsAction.scrollDown),
          isTrue,
        );
        expect(nodes(scroller()).contains(action('Profil')), isFalse);
        owner.performAction(action('Profil').id, SemanticsAction.tap);
        expect(tapped, 'Profil');
        final nextHidden = nodes(scroller()).lastWhere(
          (n) => n.flagsCollection.isHidden && n.indexInParent != null,
        );
        owner.performAction(nextHidden.id, SemanticsAction.showOnScreen);
        await t.pumpAndSettle();
        expect(controller.offset, greaterThan(620));
        final before = controller.offset;
        owner.performAction(scroller().id, SemanticsAction.scrollUp);
        await t.pumpAndSettle();
        expect(controller.offset, greaterThan(before));
        owner.performAction(scroller().id, SemanticsAction.scrollDown);
        await t.pumpAndSettle();
        expect(controller.offset, closeTo(before, 1));
        await t.dragFrom(const Offset(170, 600), const Offset(0, -180));
        await t.pumpAndSettle();
        expect(controller.offset, greaterThan(before));
        await jump(controller.position.maxScrollExtent);
        expect(
          scroller().getSemanticsData().hasAction(SemanticsAction.scrollUp),
          isFalse,
        );
        await jump(0);
        rebuild(() {
          title = 'Ernährung';
          count = 1;
        });
        await t.pumpAndSettle();
        final short = scroller().getSemanticsData();
        expect(short.scrollExtentMax, 0);
        expect(short.scrollChildCount, 1);
        expect(short.hasAction(SemanticsAction.scrollToOffset), isFalse);
        expect(short.hasAction(SemanticsAction.scrollUp), isFalse);
        rebuild(() => count = 30);
        await t.pumpAndSettle();
        expect(scroller().getSemanticsData().tooltip, named ? title : '');
        expect(scroller().getSemanticsData().scrollChildCount, 30);
        expect(
          scroller().getSemanticsData().hasAction(
            SemanticsAction.scrollToOffset,
          ),
          isTrue,
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
