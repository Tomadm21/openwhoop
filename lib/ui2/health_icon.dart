import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Uses the SF Symbol installed on the iPhone. Older systems and other
/// platforms retain the supplied icon at the same layout size.
class SystemSymbol extends StatelessWidget {
  const SystemSymbol(
    this.name,
    this.fallback, {
    super.key,
    required this.color,
    this.size = 22,
  });
  final String name;
  final IconData fallback;
  final Color color;
  final double size;

  static const _channel = MethodChannel('openstrap/system_symbol');
  static final _images = <String, Future<Uint8List?>>{};
  static Future<Uint8List?> _load(String name) async {
    try {
      return await _channel.invokeMethod<Uint8List>('image', name);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(fallback, size: size, color: color);
    if (defaultTargetPlatform != TargetPlatform.iOS) return icon;
    return SizedBox.square(
      dimension: size,
      child: FutureBuilder<Uint8List?>(
        future: _images.putIfAbsent(name, () => _load(name)),
        builder: (_, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null) return icon;
          return Image.memory(
            bytes,
            fit: BoxFit.contain,
            color: color,
            colorBlendMode: BlendMode.srcIn,
            excludeFromSemantics: true,
          );
        },
      ),
    );
  }
}

String? healthSymbolName(IconData? icon) => _symbols[icon];

final _symbols = <IconData, String>{
  LucideIcons.activity: 'waveform.path.ecg',
  LucideIcons.heart: 'heart.fill',
  LucideIcons.heartPulse: 'heart.text.square.fill',
  LucideIcons.moon: 'moon.fill',
  LucideIcons.bedDouble: 'bed.double.fill',
  LucideIcons.wind: 'wind',
  LucideIcons.flame: 'flame.fill',
  LucideIcons.dumbbell: 'dumbbell.fill',
  LucideIcons.utensils: 'fork.knife',
  LucideIcons.watch: 'applewatch',
  LucideIcons.brain: 'brain.head.profile',
  LucideIcons.glassWater: 'drop.fill',
  CupertinoIcons.play_fill: 'play.fill',
  LucideIcons.play: 'play.fill',
  LucideIcons.chartLine: 'chart.xyaxis.line',
  LucideIcons.settings: 'gearshape.fill',
  LucideIcons.circlePlus: 'plus.circle.fill',
  LucideIcons.plus: 'plus',
  LucideIcons.circleHelp: 'questionmark.circle',
  LucideIcons.database: 'externaldrive.fill',
  LucideIcons.plug: 'powerplug.fill',
  LucideIcons.languages: 'globe',
  LucideIcons.userPen: 'person.crop.circle',
  LucideIcons.download: 'square.and.arrow.down',
  LucideIcons.fileText: 'doc.text',
  LucideIcons.triangleAlert: 'exclamationmark.triangle',
  LucideIcons.thermometer: 'thermometer.medium',
  LucideIcons.alarmClock: 'alarm',
  LucideIcons.alarmClockCheck: 'alarm.fill',
  LucideIcons.annoyed: 'face.dashed',
  LucideIcons.appWindow: 'macwindow',
  LucideIcons.apple: 'apple.logo',
  LucideIcons.archive: 'archivebox',
  LucideIcons.arrowDown: 'arrow.down',
  LucideIcons.arrowDownRight: 'arrow.down.right',
  LucideIcons.arrowLeft: 'arrow.backward',
  LucideIcons.arrowLeftRight: 'arrow.left.and.right',
  LucideIcons.arrowRight: 'arrow.forward',
  LucideIcons.arrowUp: 'arrow.up',
  LucideIcons.arrowUpDown: 'arrow.up.arrow.down',
  LucideIcons.arrowUpRight: 'arrow.up.right',
  LucideIcons.audioWaveform: 'waveform',
  LucideIcons.baby: 'figure.child',
  LucideIcons.badgeCheck: 'checkmark.seal',
  LucideIcons.battery: 'battery.50',
  LucideIcons.batteryCharging: 'battery.100percent.bolt',
  LucideIcons.batteryFull: 'battery.100',
  LucideIcons.batteryLow: 'battery.25',
  LucideIcons.batteryMedium: 'battery.50',
  LucideIcons.beef: 'fork.knife',
  LucideIcons.bell: 'bell',
  LucideIcons.bellOff: 'bell.slash',
  LucideIcons.bellRing: 'bell.badge',
  LucideIcons.bike: 'bicycle',
  LucideIcons.bluetooth: 'antenna.radiowaves.left.and.right',
  LucideIcons.bluetoothOff: 'antenna.radiowaves.left.and.right.slash',
  LucideIcons.bluetoothSearching: 'dot.radiowaves.left.and.right',
  LucideIcons.boxes: 'shippingbox',
  LucideIcons.bug: 'ladybug',
  LucideIcons.calendar: 'calendar',
  LucideIcons.calendarClock: 'calendar.badge.clock',
  LucideIcons.calendarDays: 'calendar',
  LucideIcons.calendarOff: 'calendar.badge.minus',
  LucideIcons.calendarPlus: 'calendar.badge.plus',
  LucideIcons.cameraOff: 'camera.fill.badge.ellipsis',
  LucideIcons.chartColumn: 'chart.bar',
  LucideIcons.chartGantt: 'chart.bar.xaxis',
  LucideIcons.chartNoAxesColumn: 'chart.bar.fill',
  LucideIcons.check: 'checkmark',
  LucideIcons.checkSquare: 'checkmark.square',
  LucideIcons.chevronDown: 'chevron.down',
  LucideIcons.chevronLeft: 'chevron.backward',
  LucideIcons.chevronRight: 'chevron.forward',
  LucideIcons.chevronUp: 'chevron.up',
  LucideIcons.chevronsUpDown: 'chevron.up.chevron.down',
  LucideIcons.circle: 'circle',
  LucideIcons.circleAlert: 'exclamationmark.circle',
  LucideIcons.circleCheck: 'checkmark.circle',
  LucideIcons.circleCheckBig: 'checkmark.circle.fill',
  LucideIcons.circleDashed: 'circle.dashed',
  LucideIcons.circleDot: 'circle.inset.filled',
  LucideIcons.circleOff: 'circle.slash',
  LucideIcons.circleSlash: 'circle.slash',
  LucideIcons.clipboardList: 'list.clipboard',
  LucideIcons.clock: 'clock',
  LucideIcons.cloud: 'cloud',
  LucideIcons.cloudOff: 'cloud.slash',
  LucideIcons.cloudSun: 'cloud.sun',
  LucideIcons.cloudUpload: 'icloud.and.arrow.up',
  LucideIcons.code: 'chevron.left.forwardslash.chevron.right',
  LucideIcons.columns2: 'rectangle.split.2x1',
  LucideIcons.copy: 'document.on.document',
  LucideIcons.cpu: 'cpu',
  LucideIcons.databaseBackup: 'externaldrive.badge.timemachine',
  LucideIcons.databaseZap: 'externaldrive.badge.exclamationmark',
  LucideIcons.dog: 'dog',
  LucideIcons.dot: 'circle.fill',
  LucideIcons.downloadCloud: 'icloud.and.arrow.down',
  LucideIcons.droplet: 'drop',
  LucideIcons.eggFried: 'frying.pan',
  LucideIcons.ellipsis: 'ellipsis',
  LucideIcons.equal: 'equal',
  LucideIcons.externalLink: 'arrow.up.right.square',
  LucideIcons.fileSpreadsheet: 'tablecells',
  LucideIcons.fileWarning: 'document.badge.ellipsis',
  LucideIcons.flag: 'flag',
  LucideIcons.flaskConical: 'flask',
  LucideIcons.folder: 'folder',
  LucideIcons.folderClosed: 'folder.fill',
  LucideIcons.footprints: 'shoeprints.fill',
  LucideIcons.frown: 'face.dashed',
  LucideIcons.gauge: 'gauge.with.needle',
  LucideIcons.ghost: 'figure.run.square.stack',
  LucideIcons.hammer: 'hammer',
  LucideIcons.hand: 'hand.raised',
  LucideIcons.hardDriveDownload: 'externaldrive.badge.checkmark',
  LucideIcons.heartHandshake: 'hands.sparkles',
  LucideIcons.heartOff: 'heart.slash',
  LucideIcons.hourglass: 'hourglass',
  LucideIcons.house: 'house',
  LucideIcons.image: 'photo',
  LucideIcons.imageOff: 'photo.badge.exclamationmark',
  LucideIcons.imagePlus: 'photo.badge.plus',
  LucideIcons.info: 'info.circle',
  LucideIcons.keyRound: 'key',
  LucideIcons.laugh: 'face.smiling',
  LucideIcons.layers: 'square.3.layers.3d',
  LucideIcons.layoutGrid: 'square.grid.2x2',
  LucideIcons.leaf: 'leaf',
  LucideIcons.lifeBuoy: 'lifesaver',
  LucideIcons.lightbulb: 'lightbulb',
  LucideIcons.list: 'list.bullet',
  LucideIcons.listChecks: 'checklist',
  LucideIcons.listOrdered: 'list.number',
  LucideIcons.listTree: 'list.bullet.indent',
  LucideIcons.loader: 'progress.indicator',
  LucideIcons.locateFixed: 'location.circle',
  LucideIcons.lock: 'lock',
  LucideIcons.logIn: 'rectangle.and.arrow.forward',
  LucideIcons.logOut: 'rectangle.portrait.and.arrow.right',
  LucideIcons.map: 'map',
  LucideIcons.mapPin: 'mappin',
  LucideIcons.mapPinOff: 'mappin.slash',
  LucideIcons.medal: 'medal',
  LucideIcons.meh: 'face.dashed',
  LucideIcons.messageSquare: 'message',
  LucideIcons.messageSquarePlus: 'plus.message',
  LucideIcons.messageSquareWarning: 'exclamationmark.bubble',
  LucideIcons.messagesSquare: 'bubble.left.and.bubble.right',
  LucideIcons.minimize2: 'arrow.down.right.and.arrow.up.left',
  LucideIcons.minus: 'minus',
  LucideIcons.moonStar: 'moon.stars',
  LucideIcons.mountain: 'mountain.2',
  LucideIcons.mountainSnow: 'mountain.2.fill',
  LucideIcons.moveUp: 'arrow.up',
  LucideIcons.moveUpRight: 'arrow.up.right',
  LucideIcons.music: 'music.note',
  LucideIcons.notebookPen: 'square.and.pencil',
  LucideIcons.pause: 'pause.fill',
  LucideIcons.pencil: 'pencil',
  LucideIcons.personStanding: 'figure.stand',
  LucideIcons.pill: 'pill',
  LucideIcons.pin: 'pin',
  LucideIcons.pointer: 'hand.point.up.left',
  LucideIcons.power: 'power',
  LucideIcons.rabbit: 'hare',
  LucideIcons.radar: 'dot.scope',
  LucideIcons.radio: 'radio',
  LucideIcons.refreshCcw: 'arrow.counterclockwise',
  LucideIcons.refreshCw: 'arrow.clockwise',
  LucideIcons.repeat: 'repeat',
  LucideIcons.repeat2: 'repeat',
  LucideIcons.rotateCw: 'rotate.right',
  LucideIcons.ruler: 'ruler',
  LucideIcons.sailboat: 'sailboat',
  LucideIcons.salad: 'leaf',
  LucideIcons.scale: 'scalemass',
  LucideIcons.scanBarcode: 'barcode.viewfinder',
  LucideIcons.scatterChart: 'chart.dots.scatter',
  LucideIcons.search: 'magnifyingglass',
  LucideIcons.searchX: 'minus.magnifyingglass',
  LucideIcons.send: 'paperplane',
  LucideIcons.share2: 'square.and.arrow.up',
  LucideIcons.shieldCheck: 'checkmark.shield',
  LucideIcons.shoppingBag: 'bag',
  LucideIcons.skipForward: 'forward.end.fill',
  LucideIcons.sliders: 'slider.horizontal.3',
  LucideIcons.smartphone: 'iphone',
  LucideIcons.smile: 'face.smiling',
  LucideIcons.snowflake: 'snowflake',
  LucideIcons.sparkles: 'sparkles',
  LucideIcons.sprout: 'leaf.fill',
  LucideIcons.square: 'square',
  LucideIcons.stethoscope: 'stethoscope',
  LucideIcons.sun: 'sun.max',
  LucideIcons.sunMoon: 'sun.max.trianglebadge.exclamationmark',
  LucideIcons.sunrise: 'sunrise',
  LucideIcons.sunset: 'sunset',
  LucideIcons.table: 'tablecells',
  LucideIcons.tag: 'tag',
  LucideIcons.target: 'target',
  LucideIcons.testTube: 'testtube.2',
  LucideIcons.timer: 'timer',
  LucideIcons.trash2: 'trash',
  LucideIcons.trees: 'tree',
  LucideIcons.trendingDown: 'chart.line.downtrend.xyaxis',
  LucideIcons.trendingUp: 'chart.line.uptrend.xyaxis',
  LucideIcons.trophy: 'trophy',
  LucideIcons.undo2: 'arrow.uturn.backward',
  LucideIcons.unlink: 'link.badge.plus',
  LucideIcons.upload: 'square.and.arrow.up',
  LucideIcons.userCheck: 'person.crop.circle.badge.checkmark',
  LucideIcons.userRound: 'person.crop.circle',
  LucideIcons.users: 'person.2',
  LucideIcons.vibrate: 'wave.3.right',
  LucideIcons.volleyball: 'volleyball',
  LucideIcons.wandSparkles: 'wand.and.stars',
  LucideIcons.waves: 'water.waves',
  LucideIcons.workflow: 'point.3.connected.trianglepath.dotted',
  LucideIcons.x: 'xmark',
  LucideIcons.zap: 'bolt',
  LucideIcons.zoomIn: 'plus.magnifyingglass',
  LucideIcons.zoomOut: 'minus.magnifyingglass',
};

class HealthIcon extends StatelessWidget {
  const HealthIcon(
    this.icon, {
    super.key,
    this.color,
    this.size,
    this.semanticLabel,
  });
  final IconData? icon;
  final Color? color;
  final double? size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final symbol = healthSymbolName(icon);
    if (symbol == null ||
        icon == null ||
        defaultTargetPlatform != TargetPlatform.iOS) {
      return Icon(icon, size: size, color: color, semanticLabel: semanticLabel);
    }
    final theme = IconTheme.of(context);
    return Semantics(
      label: semanticLabel,
      child: SystemSymbol(
        symbol,
        icon!,
        size: size ?? theme.size ?? 24,
        color:
            color ?? theme.color ?? CupertinoColors.label.resolveFrom(context),
      ),
    );
  }
}

Widget healthIcon(IconData? icon, {required Color color, double size = 22}) =>
    HealthIcon(icon, color: color, size: size);
