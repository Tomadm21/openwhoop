import 'package:openstrap_edge/ui2/activity/lift_pose.dart';
import 'package:test/test.dart';

void main() {
  test('the whole path stays finite and articulated on both sides', () {
    for (final m in LiftMotion.values) {
      LiftPose? previous;
      for (var i = 0; i <= 100; i++) {
        final p = LiftPose(m, i / 100);
        final reason = '${m.key} at $i%';
        expect(
          (p.chest - p.pelvis).length,
          closeTo(.56, .0001),
          reason: reason,
        );
        for (final j in [0, 1]) {
          final a = p.arms[j], l = p.legs[j];
          expect(
            (a.shoulder - a.elbow).length,
            closeTo(.32, .005),
            reason: reason,
          );
          expect(
            (a.elbow - a.hand).length,
            inInclusiveRange(.23, .325),
            reason: reason,
          );
          expect((l.knee - l.ankle).length, closeTo(.44, .001), reason: reason);
          expect((l.knee - l.hip).length, closeTo(.44, .001), reason: reason);
          if (previous != null) {
            expect(
              (a.elbow - previous.arms[j].elbow).length,
              lessThan(.07),
              reason: reason,
            );
            expect(
              (l.knee - previous.legs[j].knee).length,
              lessThan(.04),
              reason: reason,
            );
          }
        }
        for (final prop in p.props) {
          expect((prop.a - prop.b).length, greaterThan(0), reason: reason);
        }
        previous = p;
      }
    }
  });

  test(
    'pull-up lifts the body, pulldown moves the bar, leg raise pivots at the hips',
    () {
      for (final m in [
        LiftMotion.pullUp,
        LiftMotion.legRaise,
        LiftMotion.pulldown,
      ]) {
        final start = LiftPose(m, 0), end = LiftPose(m, 1);
        final travel = (start.arms.first.hand - end.arms.first.hand).length;
        if (m == LiftMotion.pulldown) {
          expect(travel, greaterThan(.5));
        } else {
          expect(travel, 0);
        }
        if (m == LiftMotion.pullUp) {
          expect(end.head.y - .12, greaterThan(end.arms.first.hand.y));
        } else {
          expect((end.chest - start.chest).length, 0);
        }
        if (m == LiftMotion.legRaise) {
          expect(end.legs.first.ankle.x, greaterThan(.85));
        }
      }
    },
  );

  test('squats keep feet planted and use distinct rack positions', () {
    for (final m in [LiftMotion.squat, LiftMotion.frontSquat]) {
      final upright = LiftPose(m, 0), deep = LiftPose(m, 1);
      expect((upright.legs.first.ankle - deep.legs.first.ankle).length, 0);
      expect(deep.pelvis.y, lessThan(upright.pelvis.y - .45));
      final arm = deep.arms.first;
      if (m == LiftMotion.frontSquat) {
        expect(arm.hand.x, greaterThan(arm.shoulder.x));
        expect(arm.elbow.y, greaterThanOrEqualTo(arm.shoulder.y));
      } else {
        expect(arm.hand.x, lessThan(arm.shoulder.x));
      }
    }
  });

  test('floor pull, hip hinge, bridge and sled move different endpoints', () {
    final floor = LiftPose(LiftMotion.deadlift, 0);
    expect(floor.arms.first.hand.y, closeTo(.245, .01));
    final hinge = LiftPose(LiftMotion.romanian, 1);
    expect(hinge.arms.first.hand.y, greaterThan(.35));
    expect(hinge.pelvis.y, greaterThan(floor.pelvis.y));
    final bridge = LiftPose(LiftMotion.thrust, 1);
    expect(bridge.chest.y, closeTo(bridge.legs.first.knee.y, .001));
    expect(bridge.pelvis.y, closeTo(bridge.chest.y, .001));
    final sled = LiftPose(LiftMotion.legPress, 1);
    final start = LiftPose(LiftMotion.legPress, 0);
    expect((sled.pelvis - start.pelvis).length, 0);
    expect(
      (sled.legs.first.ankle - start.legs.first.ankle).length,
      greaterThan(.30),
    );
  });

  test(
    'plank holds still, push-up lowers as a unit and fly never crosses hands',
    () {
      for (final m in [LiftMotion.pushUp, LiftMotion.plank]) {
        final start = LiftPose(m, 0), end = LiftPose(m, 1);
        expect((end.arms.first.hand - start.arms.first.hand).length, 0);
        expect(
          start.chest.y - end.chest.y,
          m == LiftMotion.plank ? equals(0) : greaterThan(.4),
        );
        expect(
          (end.spine - (end.legs.first.hip - end.legs.first.ankle).unit).length,
          lessThan(.001),
        );
      }
      final fly = LiftPose(LiftMotion.fly, 1);
      expect(fly.arms.last.hand.z, inInclusiveRange(.025, .06));
      expect(fly.arms.first.hand.z, lessThan(0));
    },
  );

  test(
    'the bench starts raised, dumbbells start low and curls keep elbows fixed',
    () {
      for (final m in [LiftMotion.bench, LiftMotion.incline]) {
        final start = LiftPose(m, 0), end = LiftPose(m, 1);
        expect(
          end.arms.first.hand.y - start.arms.first.hand.y,
          m == LiftMotion.bench ? lessThan(-.4) : greaterThan(.4),
        );
        expect(
          start.props.where((prop) => prop.kind == LiftProp.bar),
          hasLength(m == LiftMotion.bench ? 1 : 2),
        );
      }
      for (final m in [
        LiftMotion.curl,
        LiftMotion.pushdown,
        LiftMotion.extension,
      ]) {
        final a = LiftPose(m, 0).arms.first, b = LiftPose(m, 1).arms.first;
        expect((a.elbow - b.elbow).length, 0);
        expect(
          b.hand.y - a.hand.y,
          m == LiftMotion.curl ? greaterThan(.5) : lessThan(-.4),
        );
      }
      final row = LiftPose(LiftMotion.row, 1);
      expect(row.arms.first.elbow.x, lessThan(row.chest.x));
      final press = LiftPose(LiftMotion.press, 1);
      expect(press.arms.first.hand.y, greaterThan(press.head.y));
    },
  );
}
