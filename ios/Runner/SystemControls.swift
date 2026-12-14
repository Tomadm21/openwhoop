import Flutter
import UIKit

/// System controls live in Flutter's platform-view hierarchy, above the actual
/// page, so UIKit can sample its backdrop and apply the user's material traits.
final class SystemControlFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier id: Int64, arguments args: Any?) -> FlutterPlatformView {
    SystemControl(frame: frame, id: id, parameters: args as? [String: Any] ?? [:], messenger: messenger)
  }
}

private final class SystemControl: NSObject, FlutterPlatformView, UITabBarDelegate,
  UILargeContentViewerInteractionDelegate {
  private let control: UIView
  private let channel: FlutterMethodChannel
  private var titles: [String] = []
  private var symbols: [String] = []

  init(frame: CGRect, id: Int64, parameters: [String: Any], messenger: FlutterBinaryMessenger) {
    if parameters["kind"] as? String == "tabs" {
      control = UITabBar(frame: frame)
    } else if parameters["kind"] as? String == "segments" {
      control = UISegmentedControl(frame: frame)
    } else {
      control = UIButton(type: .system)
      control.frame = frame
    }
    channel = FlutterMethodChannel(name: "openstrap/system_control/\(id)", binaryMessenger: messenger)
    super.init()
    control.backgroundColor = .clear
    control.isOpaque = false
    if let bar = control as? UITabBar {
      // UIKit supplies the floating material, contrast and Reduce Transparency.
      // An explicit clear appearance suppresses the system background.
      bar.isTranslucent = true
      bar.delegate = self
      bar.showsLargeContentViewer = true
      bar.scalesLargeContentImage = true
      bar.addInteraction(UILargeContentViewerInteraction(delegate: self))
      // The platform view can be visible before Flutter installs its tap
      // handler, particularly on a cold launch. Expose both together.
      if #available(iOS 26.0, *) {
        bar.isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(updateTabText),
          name: UIContentSizeCategory.didChangeNotification, object: nil)
      }
    }
    if let segments = control as? UISegmentedControl {
      segments.addTarget(self, action: #selector(selectSegment(_:)), for: .valueChanged)
    }
    if let button = control as? UIButton, parameters["kind"] as? String != "menu" {
      // Flutter owns the full 44 pt hit area, keyboard actions and VoiceOver.
      // Avoid duplicate events and delayed touch-up inside a scroll view.
      button.isUserInteractionEnabled = false
      button.accessibilityElementsHidden = true
      button.isAccessibilityElement = false
    }
    update(parameters)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "routesTabTaps" {
        if #available(iOS 26.0, *) { result(self?.control is UITabBar) } else { result(false) }
        return
      }
      if call.method == "showTabs" {
        self?.updateTabText()
        (self?.control as? UITabBar)?.isHidden = false
        result(nil)
        return
      }
      if call.method == "tapTab", let point = call.arguments as? [Double], point.count == 2 {
        self?.tapTab(at: CGPoint(x: point[0], y: point[1]))
        result(nil)
        return
      }
      guard call.method == "update", let parameters = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented); return
      }
      self?.update(parameters)
      result(nil)
    }
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
    channel.setMethodCallHandler(nil)
  }
  func view() -> UIView { control }

  private func update(_ parameters: [String: Any]) {
    control.overrideUserInterfaceStyle = parameters["dark"] as? Bool == true ? .dark : .light
    let labels = parameters["titles"] as? [String] ?? []
    let images = parameters["symbols"] as? [String] ?? []
    if let bar = control as? UITabBar {
      if labels != titles || symbols != images {
        let largeConfig = UIImage.SymbolConfiguration(pointSize: 32, weight: .medium)
        bar.items = zip(labels, images).enumerated().map { index, pair in
          let image = UIImage(systemName: pair.1)
          let item = UITabBarItem(title: pair.0, image: image, tag: index)
          item.largeContentSizeImage = UIImage(systemName: pair.1, withConfiguration: largeConfig) ?? image
          return item
        }
      }
      if #available(iOS 26.0, *), labels != titles || symbols != images { updateTabText() }
      if let index = parameters["index"] as? Int, let items = bar.items,
         items.indices.contains(index) {
        if bar.selectedItem !== items[index] {
          bar.selectedItem = items[index]
        }
        bar.largeContentTitle = items[index].title
        bar.largeContentImage = items[index].largeContentSizeImage ?? items[index].image
      }
    } else if let segments = control as? UISegmentedControl {
      if labels != titles {
        segments.apportionsSegmentWidthsByContent = true
        segments.removeAllSegments()
        for (index, label) in labels.enumerated() {
          segments.insertSegment(withTitle: label, at: index, animated: false)
        }
      }
      segments.selectedSegmentIndex = parameters["index"] as? Int ?? UISegmentedControl.noSegment
    } else if let button = control as? UIButton {
      button.isEnabled = parameters["enabled"] as? Bool ?? true
      switch parameters["kind"] as? String {
      case "menu":
        let selected = parameters["index"] as? Int
        var config = UIButton.Configuration.plain()
        config.title = selected.flatMap { labels.indices.contains($0) ? labels[$0] : nil }
        config.image = UIImage(systemName: "chevron.up.chevron.down")
        config.preferredSymbolConfigurationForImage = .init(textStyle: .caption1)
        config.imagePlacement = .trailing
        config.imagePadding = 6
        config.titleLineBreakMode = .byWordWrapping
        button.configuration = config
        button.showsMenuAsPrimaryAction = true
        button.menu = UIMenu(children: labels.enumerated().map { index, label in
          UIAction(title: label, state: index == selected ? .on : .off) { [weak self] _ in
            self?.channel.invokeMethod("activate", arguments: index)
          }
        })
      case "action":
        let soft = parameters["soft"] as? Bool == true
        let monochrome = parameters["monochrome"] as? Bool == true
        // The neutral secondary fill already includes its opacity. Applying
        // UIKit's tinted configuration here would attenuate it a second time.
        var config: UIButton.Configuration = soft && !monochrome ? .tinted() : .filled()
        config.cornerStyle = .capsule
        config.buttonSize = .large
        config.title = labels.first
        config.titleAlignment = .center
        config.titleLineBreakMode = .byWordWrapping
        config.image = parameters["busy"] as? Bool == true ? nil : images.first.flatMap { UIImage(systemName: $0) }
        config.imagePadding = 8
        config.preferredSymbolConfigurationForImage = .init(textStyle: .body)
        config.showsActivityIndicator = parameters["busy"] as? Bool == true
        if let argb = (parameters["tint"] as? NSNumber)?.uint32Value {
          config.baseBackgroundColor = UIColor(red: CGFloat((argb >> 16) & 255) / 255,
            green: CGFloat((argb >> 8) & 255) / 255, blue: CGFloat(argb & 255) / 255,
            alpha: CGFloat(argb >> 24) / 255)
        }
        config.baseForegroundColor = soft ? .label : (monochrome ? .systemBackground : .white)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
          var attributes = incoming
          attributes.font = .preferredFont(forTextStyle: .headline)
          return attributes
        }
        button.configuration = config
      default:
        var config: UIButton.Configuration
        if #available(iOS 26.0, *) { config = .glass() } else { config = .tinted() }
        config.cornerStyle = .capsule
        config.baseForegroundColor = .label
        config.contentInsets = .zero
        let initial = parameters["initial"] as? String
        if let caption = parameters["caption"] as? String {
          config.title = initial.map { "\($0) · \(caption)" } ?? caption
          config.imagePadding = 4
          config.preferredSymbolConfigurationForImage = .init(textStyle: .subheadline)
        } else {
          config.title = initial
        }
        if initial == nil, let symbol = images.first { config.image = UIImage(systemName: symbol) }
        button.configuration = config
        button.accessibilityLabel = labels.first
      }
    }
    titles = labels
    symbols = images
  }

  @objc private func updateTabText() {
    guard let bar = control as? UITabBar, let items = bar.items, !items.isEmpty else { return }
    // A standalone UITabBar caps its own content-size trait. The application
    // still receives the category selected in Settings.
    let larger = UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory
    let labelWidth = (bar.bounds.width - 40) / CGFloat(items.count) - 4
    for item in items {
      let title = (item.title ?? "") as NSString
      let width = title.size(withAttributes: [.font: UIFont.boldSystemFont(ofSize: 12)]).width
      let enlarge = larger && width <= labelWidth
      for state: UIControl.State in [.normal, .selected] {
        let font = UIFont.systemFont(ofSize: 12, weight: state == .selected ? .bold : .medium)
        item.setTitleTextAttributes(enlarge ? [.font: font] : nil, for: state)
      }
    }
  }

  // UIKit lays out the items, including localized titles and RTL ordering.
  // Route the winning Flutter tap to the item UIKit places at this point.
  private func tapTab(at point: CGPoint) {
    guard let bar = control as? UITabBar else { return }
    var target = bar.hitTest(point, with: nil)
    while let view = target, view !== bar {
      if let button = view as? UIControl, button.isEnabled,
         button.allControlEvents.contains(.primaryActionTriggered) {
        button.sendActions(for: .primaryActionTriggered)
        return
      }
      target = view.superview
    }
  }

  private func tabItem(at point: CGPoint) -> UITabBarItem? {
    guard let bar = control as? UITabBar, let items = bar.items, !items.isEmpty,
          bar.bounds.width > 0, bar.bounds.contains(point) else { return nil }
    let slot = bar.bounds.width / CGFloat(items.count)
    let clamped = max(0, min(items.count - 1, Int(point.x / slot)))
    let index = bar.effectiveUserInterfaceLayoutDirection == .rightToLeft
      ? items.count - 1 - clamped
      : clamped
    return items[index]
  }

  func largeContentViewerInteraction(
    _ interaction: UILargeContentViewerInteraction,
    itemAt point: CGPoint
  ) -> (any UILargeContentViewerItem)? {
    guard let bar = control as? UITabBar, let item = tabItem(at: point) else { return nil }
    bar.largeContentTitle = item.title
    bar.largeContentImage = item.largeContentSizeImage ?? item.image
    return bar
  }

  func largeContentViewerInteraction(
    _ interaction: UILargeContentViewerInteraction,
    didEndOn item: (any UILargeContentViewerItem)?,
    at point: CGPoint
  ) {
    guard item != nil, let tabItem = tabItem(at: point) else { return }
    channel.invokeMethod("activate", arguments: tabItem.tag)
  }

  @objc private func selectSegment(_ sender: UISegmentedControl) {
    channel.invokeMethod("activate", arguments: sender.selectedSegmentIndex)
  }


  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    channel.invokeMethod("activate", arguments: item.tag)
  }
}
