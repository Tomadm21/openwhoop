import 'dart:math' as math;

/// Local coordinates of the demonstration, in metres. X points forwards
/// when standing, Y up, Z across the bar. No user measurements are involved.
class Point3 {
  const Point3(this.x, this.y, [this.z = 0]);
  final double x, y, z;

  Point3 operator +(Point3 b) => Point3(x + b.x, y + b.y, z + b.z);
  Point3 operator -(Point3 b) => Point3(x - b.x, y - b.y, z - b.z);
  Point3 operator *(double k) => Point3(x * k, y * k, z * k);
  Point3 across(double width) => Point3(x, y, z + width);
  double dot(Point3 b) => x * b.x + y * b.y + z * b.z;
  double get length => math.sqrt(dot(this));
  Point3 get unit => this * (1 / length);
}

enum LiftMotion {
  bench('bench_press'),
  incline('incline_db_press'),
  fly('cable_fly'),
  pushUp('push_up'),
  press('overhead_press'),
  pushdown('triceps_pushdown'),
  extension('overhead_extension'),
  row('barbell_row'),
  pulldown('lat_pulldown'),
  pullUp('pull_up'),
  curl('barbell_curl'),
  squat('back_squat'),
  frontSquat('front_squat'),
  deadlift('deadlift'),
  romanian('romanian_deadlift'),
  thrust('hip_thrust'),
  legPress('leg_press'),
  plank('plank'),
  legRaise('hanging_leg_raise');

  const LiftMotion(this.key);
  final String key;

  static final byKey = Map<String, LiftMotion>.unmodifiable({
    for (final m in values) m.key: m,
  });
}

enum LiftProp { bar, plate, pad, platform, frame, cable }

typedef Prop = ({LiftProp kind, Point3 a, Point3 b, double radius});
typedef Arm = ({Point3 shoulder, Point3 elbow, Point3 hand});
typedef Leg = ({Point3 hip, Point3 knee, Point3 ankle, Point3 toe});

/// The torso is rigid. Given the two ends of a limb, the hinge lies on
/// their perpendicular bisector, in the plane selected by [bend].
Point3 _hinge(Point3 a, Point3 b, Point3 bend, double bone) {
  final axis = (b - a).unit;
  final normal = (bend - axis * axis.dot(bend)).unit;
  final half = (b - a).length / 2;
  assert(half <= bone + 1e-8);
  return (a + b) * .5 +
      normal * math.sqrt(math.max(0, bone * bone - half * half));
}

const _up = Point3(0, 1);
const _forward = Point3(1, 0);
Point3 _tilt(double radians) => Point3(math.sin(radians), math.cos(radians));

/// One sample on the outward path. The return retraces the same path.
class LiftPose {
  final List<Arm> arms = [];
  final List<Leg> legs = [];
  final List<Prop> props = [];
  late final Point3 pelvis, chest;

  Point3 get spine => (chest - pelvis).unit;
  Point3 get facing => Point3(spine.y, -spine.x);
  Point3 get head => chest + spine * .20;

  void _prop(LiftProp kind, Point3 a, Point3 b, double radius) =>
      props.add((kind: kind, a: a, b: b, radius: radius));

  void _bar(Point3 centre, {double width = .77, double plate = .15}) {
    _prop(LiftProp.bar, centre.across(-width), centre.across(width), .019);
    if (plate == 0) return;
    for (final sign in [-1.0, 1.0]) {
      final inner = centre.across((width - .10) * sign);
      _prop(LiftProp.plate, inner, inner.across(.055 * sign), plate);
    }
  }

  void _bench(Point3 a, Point3 b) {
    _prop(LiftProp.pad, a, b, .065);
    for (final f in [.17, .83]) {
      final p = a + (b - a) * f;
      _prop(LiftProp.frame, p, Point3(p.x, .025), .025);
    }
  }

  LiftPose(LiftMotion lift, double phase) {
    assert(phase >= 0 && phase <= 1);
    const arm = .32, leg = .44, trunk = .56;
    final t = lift == LiftMotion.plank ? 0.0 : phase;
    var hip = const Point3(0, .96);
    var back = _up;
    var shin = 0.0;
    var stance = .10;
    var hipWidth = .10;
    var foot = const Point3(0, .08);
    var grip = .24;
    var bend = const Point3(-1, 0, .3);
    Point3? bar;
    Point3? knee;
    var toe = const Point3(.18, -.04);

    switch (lift) {
      case LiftMotion.squat:
      case LiftMotion.frontSquat:
        final front = lift == LiftMotion.frontSquat;
        stance = hipWidth = .14;
        shin = (front ? .76 : .65) * t;
        back = _tilt((front ? .24 : .54) * math.sin(t * math.pi / 2));
        hip = foot + (_tilt(shin) + _tilt(-(front ? 1.52 : 1.63) * t)) * leg;
        grip = front ? .21 : .36;
        bend = const Point3(-.5, -1, .2);
      case LiftMotion.row:
      case LiftMotion.romanian:
      case LiftMotion.deadlift:
        final depth = lift == LiftMotion.deadlift ? 1 - t : t;
        final row = lift == LiftMotion.row;
        final rdl = lift == LiftMotion.romanian;
        shin = row ? .14 : (rdl ? .07 : .24) * depth;
        final thigh = row ? .72 : (rdl ? .59 : 1.08) * depth;
        hip = foot + (_tilt(shin) + _tilt(-thigh)) * leg;
        back = _tilt(row ? .98 : (rdl ? 1.33 : 1.28) * depth);
        grip = row ? .29 : .215;
        bend = const Point3(-1, .4, .25);
      case LiftMotion.pushUp:
      case LiftMotion.plank:
        final hold = lift == LiftMotion.plank;
        back = _tilt(math.pi / 2 - (hold ? .163 : .38 - .32 * t));
        foot = const Point3(0, .132);
        toe = const Point3(-.10, -.092);
        hip = foot + back * (2 * leg);
        knee = foot + back * leg;
        grip = hold ? .18 : .28;
        bend = const Point3(-1, 0, .65);
      case LiftMotion.bench:
      case LiftMotion.incline:
        final incline = lift == LiftMotion.incline;
        back = _tilt(-math.pi / 2 + (incline ? .45 : 0));
        hip = const Point3(0, .57);
        foot = const Point3(.53, .08);
        stance = .18;
        _bench(hip - _up * .15, hip + back * .85 - _up * .15);
        grip = incline ? .39 - .17 * t : .38;
        bend = const Point3(.84, 0, 1);
      case LiftMotion.thrust:
        back = _tilt(-math.pi / 2 + .49 * (1 - t));
        hip = const Point3(0, .52) - back * trunk;
        foot = const Point3(1, .08);
        _bench(const Point3(-.32, .37), const Point3(.02, .37));
        bar = hip + Point3(back.y, -back.x) * .11;
        bend = const Point3(0, -.5, 1);
      case LiftMotion.legPress:
        hip = const Point3(0, .32);
        back = _tilt(-.72);
        _bench(hip - _forward * .16, hip + back * .82 - _forward * .16);
        final rail = _tilt(.97);
        foot = hip + rail * (.85 - .32 * t);
        final plate = foot + rail * .09;
        final along = Point3(-rail.y, rail.x);
        toe = rail * .05 + along * .15;
        _prop(LiftProp.platform, plate - along * .14, plate + along * .24, .04);
        for (final side in [-.24, .24]) {
          _prop(
            LiftProp.frame,
            (hip + rail * .52).across(side),
            (hip + rail * 1.14).across(side),
            .017,
          );
          _prop(LiftProp.frame, plate, plate.across(side), .02);
        }
      case LiftMotion.pulldown:
        hip = const Point3(0, .52);
        back = _tilt(-.18);
        foot = const Point3(.44, .08);
        _bench(const Point3(-.13, .37), const Point3(.26, .37));
        _prop(
          LiftProp.pad,
          const Point3(.29, .64, -.20),
          const Point3(.29, .64, .20),
          .05,
        );
        grip = .37;
        bend = const Point3(-.28, -1.60, 1);
      case LiftMotion.pullUp:
      case LiftMotion.legRaise:
        final pull = lift == LiftMotion.pullUp;
        grip = pull ? .36 : .26;
        bar = const Point3(.16, 2.36);
        hip = Point3(0, pull ? 1.22 + .51 * t : 1.19);
        bend = const Point3(-.32, -1.60, 1);
        final down = _tilt(pull ? 0 : -t * 1.54);
        knee = hip - down * leg;
        foot = knee - down * leg;
        toe = Point3(down.y, -down.x) * .17;
      case LiftMotion.fly:
        hip = const Point3(0, .9);
      case LiftMotion.press:
        bend = Point3(.20, -1, .20 + .75 * t);
      case LiftMotion.curl:
      case LiftMotion.pushdown:
      case LiftMotion.extension:
        break;
    }

    pelvis = hip;
    chest = hip + back * trunk;
    // The equipment follows the hands, except on the fixed pull-up bar.
    switch (lift) {
      case LiftMotion.squat:
        bar = chest - facing * .095 - back * .025;
      case LiftMotion.frontSquat:
        bar = chest + facing * .075 + back * .045;
      case LiftMotion.deadlift:
      case LiftMotion.romanian:
        final x = .105 + math.sin(shin) * leg * .62;
        final reach = math.sqrt(
          4 * arm * arm - math.pow(chest.x - x, 2) - math.pow(grip - .18, 2),
        );
        bar = Point3(x, chest.y - reach);
      case LiftMotion.row:
        bar = chest + Point3(-.20 * t, -.63 + .39 * t);
      case LiftMotion.bench:
        bar = chest + Point3(.17 * t, .605 - .455 * t);
      case LiftMotion.pulldown:
        bar = chest + Point3(.21, .56 - .57 * t);
        _prop(LiftProp.cable, bar, Point3(bar.x, 1.97), .007);
      case LiftMotion.press:
        final overhead = ((t - .56) / .44).clamp(0.0, 1.0);
        bar = chest + Point3(.16 - .14 * overhead, .02 + .61 * t);
      default:
        break;
    }

    for (final side in [-1.0, 1.0]) {
      final joint = hip.across(hipWidth * side);
      final ankle =
          foot.across(stance * side) +
          (lift == LiftMotion.fly
              ? _forward * (.24 * side)
              : const Point3(0, 0));
      final Point3 mid;
      if (knee != null) {
        mid = knee.across(.10 * side);
      } else if (lift == LiftMotion.squat ||
          lift == LiftMotion.frontSquat ||
          lift == LiftMotion.row ||
          lift == LiftMotion.romanian ||
          lift == LiftMotion.deadlift) {
        mid = ankle + _tilt(shin) * leg;
      } else {
        mid = _hinge(joint, ankle, _up + _forward * .6, leg);
      }
      legs.add((hip: joint, knee: mid, ankle: ankle, toe: ankle + toe));

      final shoulder = chest.across(.18 * side);
      Point3 hand;
      Point3? elbow;
      switch (lift) {
        case LiftMotion.frontSquat:
          // The bar rests on the deltoids. Fingers fold back to the bar.
          hand = bar!.across(grip * side);
          elbow = shoulder + _tilt(1.48) * arm;
        case LiftMotion.incline:
          hand =
              chest.across(grip * side) + Point3(.17 * (1 - t), .15 + .48 * t);
          _bar(hand, width: .155, plate: .085);
        case LiftMotion.curl:
        case LiftMotion.pushdown:
          final push = lift == LiftMotion.pushdown;
          elbow = shoulder - _up * arm;
          final angle = push ? 1.20 + 1.59 * t : 2.79 - 2.29 * t;
          hand = elbow + _tilt(angle) * arm;
          if (side > 0) {
            bar = Point3(hand.x, hand.y);
            if (push) _prop(LiftProp.cable, bar, const Point3(.50, 2.06), .007);
          }
        case LiftMotion.extension:
          elbow = shoulder + _tilt(-.20) * arm;
          hand =
              elbow + _tilt(-.20 - 2.05 * t) * .29 - Point3(0, 0, .135 * side);
          if (side > 0) _bar(Point3(hand.x, hand.y), width: .19, plate: .075);
        case LiftMotion.fly:
          final sweep = .33 + t * 1.47;
          elbow =
              shoulder +
              Point3(math.sin(sweep - .24), 0, math.cos(sweep - .24) * side) *
                  arm;
          hand =
              elbow +
              Point3(math.sin(sweep + .24), 0, math.cos(sweep + .24) * side) *
                  arm;
          _prop(LiftProp.cable, hand, Point3(-.40, chest.y, side * 1.03), .008);
        case LiftMotion.pushUp:
          hand = Point3(1.33, .045, grip * side);
        case LiftMotion.plank:
          elbow = Point3(shoulder.x, .045, shoulder.z);
          hand = elbow + _forward * arm;
        case LiftMotion.legPress:
          hand = joint + Point3(-.07, .02, side * .14);
          bend = const Point3(-1, -.4, .42);
        default:
          hand = bar!.across(grip * side);
      }
      elbow ??= _hinge(
        shoulder,
        hand,
        Point3(bend.x, bend.y, bend.z * side),
        arm,
      );
      arms.add((shoulder: shoulder, elbow: elbow, hand: hand));
    }
    if (bar == null) return;
    switch (lift) {
      case LiftMotion.pulldown:
      case LiftMotion.pullUp:
      case LiftMotion.legRaise:
        _bar(bar, width: .57, plate: 0);
      case LiftMotion.pushdown:
        _bar(bar, width: .23, plate: 0);
      case LiftMotion.deadlift:
        _bar(bar, plate: .245);
      default:
        _bar(bar);
    }
  }
}
