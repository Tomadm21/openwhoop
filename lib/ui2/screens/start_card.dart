import 'package:flutter/cupertino.dart';
import '../ui2.dart';

/// Entry to the activity or breathing picker, with the number of choices it offers.
class StartCard extends StatelessWidget {
  const StartCard({
    super.key,
    required this.label,
    this.tile = false,
    required this.count,
    required this.noun,
    required this.accent,
    required this.icon,
    this.sub,
    this.onTap,
  });

  final bool tile;
  final String label, noun;
  final int count;
  final Color accent;
  final IconData icon;
  final String? sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = P.of(context);
    if (tile) {
      return actionShortcut(
        context,
        icon,
        label,
        onTap,
        semanticLabel: '$label, $count $noun',
      );
    }
    return Surface(
      elevation: 0,
      pad: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x3),
      onTap: onTap,
      child: Row(
        children: [
          RowGlyph(healthIcon(icon, size: 18, color: p.ink)),
          const SizedBox(width: S.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: F.body.copyWith(color: p.ink)),
                Text('$count $noun', style: F.over.copyWith(color: p.ink3)),
                if (sub != null)
                  Text(sub!, style: F.cap.copyWith(color: p.ink2)),
              ],
            ),
          ),
          const SizedBox(width: S.x2),
          HealthIcon(
            CupertinoIcons.chevron_forward,
            size: 14,
            color: p.chevron,
          ),
        ],
      ),
    );
  }
}
