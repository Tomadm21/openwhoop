const kMaxStrengthReps = 200;
const kMaxHoldSec = 86400;

bool validWorkAmount(Object? reps, Object? holdSec) =>
    holdSec == null || holdSec == 0
    ? reps is int && reps >= 1 && reps <= kMaxStrengthReps
    : (reps == null || reps == 0) &&
          holdSec is int &&
          holdSec >= 1 &&
          holdSec <= kMaxHoldSec;

/// Side is part of the recorded work, independent of the current catalogue.
/// The existing note column and live draft both round-trip this exact marker.
/// Never infer a side for older entries or reinterpret ordinary free text.
enum LiftSide {
  left,
  right;

  String get marker => 'openstrap:side:v1:$name';
}

LiftSide? storedSide(String exerciseKey, Object? note) {
  if (!exerciseKey.startsWith('custom_')) return null;
  if (note == LiftSide.left.marker) return LiftSide.left;
  if (note == LiftSide.right.marker) return LiftSide.right;
  return null;
}

String sideLabel(LiftSide side, bool de) => switch (side) {
  LiftSide.left => de ? 'Links' : 'Left',
  LiftSide.right => de ? 'Rechts' : 'Right',
};

String secondsLabel(bool de) => de ? 'Sekunden' : 'Seconds';

String secondsRange(bool de) => de
    ? 'Bitte 1 bis $kMaxHoldSec Sekunden eingeben.'
    : 'Enter 1 to $kMaxHoldSec seconds.';

/// One counter per session. A left/right pair counts as one working set.
/// Keep unmatched sides, never add an assumed partner or pair across lifts.
class WorkSetCounter {
  final _balance = <String, int>{};

  bool add(String key, LiftSide? side) {
    if (side == null) return true;
    final delta = side == LiftSide.left ? 1 : -1;
    final before = _balance[key] ?? 0;
    _balance[key] = before + delta;
    return before * delta >= 0;
  }
}
