// Project links shared by profile, pairing help and the gallery.

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

const kGithubUrl = 'https://github.com/Tomadm21/openwhoop';
const kIssuesUrl = '$kGithubUrl/issues';

/// Open in the user's preferred external app.
Future<bool> open3rdPartyLink(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// A brand mark (assets/icons/*.svg — official, single-fill-path logos),
/// tinted to match whatever accent its row is drawn in, same 16×16 as the
/// Lucide glyph it sits beside everywhere else in that list.
Widget Function(Color) brandGlyph(String asset) => (tint) => SvgPicture.asset(
      asset,
      width: 16,
      height: 16,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
    );
