part of 'workout_strength_review.dart';

/// The adjacent text supplies the exact set credits and accessible names.
/// Neutral shapes include both unmapped anatomy and untrained groups.
class _MuscleMap extends CustomPainter implements GuidePlot {
  _MuscleMap(this.credits, this.top, this.p);
  final Map<MuscleArea, double> credits;
  final double top;
  final P p;

  @override
  Color get guideLineColor => p.on(C.teal);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 212, size.height / 190);
    canvas.save();
    canvas.translate(size.width / 2, 0);
    canvas.scale(scale);
    final neutral = Color.alphaBlend(p.ink.withValues(alpha: .12), p.segTrack);
    Paint fill([MuscleArea? area]) {
      final score = credits[area];
      final color = score == null
          ? neutral
          : Color.lerp(neutral, guideLineColor, .35 + .65 * score / top)!;
      return Paint()..color = color;
    }

    void oval(double x, double y, double w, double h, [MuscleArea? area]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        fill(area),
      );
    }

    void shape(Path path, MuscleArea area) =>
        canvas.drawPath(path..close(), fill(area));
    for (final back in [false, true]) {
      canvas.save();
      canvas.translate(back ? 52 : -52, 0);
      oval(0, 12, 18, 23);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-6, 19, 6, 36),
          const Radius.circular(4),
        ),
        fill(),
      );
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.scale(side, 1);
        // Torso, pelvis and the portions of the limbs outside the catalogue.
        canvas.drawPath(
          Path()
            ..moveTo(0, 26)
            ..lineTo(18, 30)
            ..lineTo(13, 69)
            ..lineTo(17, 89)
            ..lineTo(0, 97)
            ..close(),
          fill(),
        );
        canvas.drawPath(
          Path()
            ..moveTo(25, 57)
            ..quadraticBezierTo(35, 59, 39, 86)
            ..lineTo(34, 88)
            ..lineTo(23, 66)
            ..close(),
          fill(),
        );
        oval(38, 93, 7, 15);
        oval(10, 125, 11, 15);
        canvas.drawPath(
          Path()
            ..moveTo(6, 130)
            ..lineTo(17, 130)
            ..lineTo(14, 174)
            ..lineTo(8, 174)
            ..close(),
          fill(),
        );
        oval(13, 178, 14, 8);
        shape(
          Path()
            ..moveTo(16, 30)
            ..quadraticBezierTo(30, 28, 29, 46)
            ..lineTo(21, 44),
          MuscleArea.shoulders,
        );
        shape(
          Path()
            ..moveTo(21, 45)
            ..lineTo(29, 48)
            ..lineTo(30, 63)
            ..quadraticBezierTo(19, 63, 21, 45),
          back ? MuscleArea.triceps : MuscleArea.biceps,
        );
        if (back) {
          shape(
            Path()
              ..moveTo(1, 27)
              ..lineTo(15, 31)
              ..lineTo(20, 46)
              ..quadraticBezierTo(14, 60, 11, 69)
              ..lineTo(1, 72),
            MuscleArea.back,
          );
          shape(
            Path()
              ..moveTo(1, 74)
              ..lineTo(13, 72)
              ..quadraticBezierTo(23, 94, 1, 93),
            MuscleArea.glutes,
          );
        } else {
          shape(
            Path()
              ..moveTo(1, 32)
              ..lineTo(15, 31)
              ..lineTo(20, 45)
              ..quadraticBezierTo(15, 52, 1, 48),
            MuscleArea.chest,
          );
          shape(
            Path()
              ..moveTo(1, 50)
              ..lineTo(15, 51)
              ..lineTo(12, 75)
              ..lineTo(1, 83),
            MuscleArea.core,
          );
        }
        shape(
          Path()
            ..moveTo(2, back ? 95 : 86)
            ..lineTo(17, back ? 91 : 82)
            ..quadraticBezierTo(21, 103, 15, 121)
            ..lineTo(5, 121),
          back ? MuscleArea.hamstrings : MuscleArea.quads,
        );
        if (back) {
          shape(
            Path()
              ..moveTo(5, 132)
              ..lineTo(16, 132)
              ..quadraticBezierTo(23, 147, 11, 162)
              ..quadraticBezierTo(3, 154, 5, 132),
            MuscleArea.calves,
          );
        }
        canvas.restore();
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MuscleMap old) => old.credits != credits || old.p != p;
}
