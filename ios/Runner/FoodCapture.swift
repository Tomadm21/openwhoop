import AVFoundation
import Flutter
import PhotosUI
import UIKit
import Vision

/// Camera images stay in memory. Dart gets an orientation-normalized preview
/// for marking portions, candidate names and recognized package text.
final class FoodCapture: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
  private var completion: FlutterResult?
  private weak var presenter: UIViewController?

  static func register(messenger: FlutterBinaryMessenger, presenter: @escaping () -> UIViewController?) {
    let capture = FoodCapture()
    WhoopScreenshot.register(messenger: messenger, presenter: presenter)
    let channel = FlutterMethodChannel(name: "openstrap/food_capture", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "suggestNames" else { result(FlutterMethodNotImplemented); return }
      guard capture.completion == nil, UIImagePickerController.isSourceTypeAvailable(.camera),
            let host = presenter(), host.viewIfLoaded?.window != nil else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      capture.completion = result
      capture.presenter = host
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async {
          guard granted else { capture.fail("denied"); return }
          guard let host = capture.presenter, host.viewIfLoaded?.window != nil,
                host.presentedViewController == nil,
                UIApplication.shared.applicationState == .active else {
            capture.fail("unavailable")
            return
          }
          let picker = UIImagePickerController()
          picker.sourceType = .camera
          picker.mediaTypes = ["public.image"]
          picker.delegate = capture
          picker.modalPresentationStyle = .fullScreen
          let overlay = UIView(frame: picker.view.bounds)
          overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
          overlay.isUserInteractionEnabled = false
          let tip = UILabel()
          tip.text = Locale.preferredLanguages.first?.hasPrefix("de") == true
            ? "Etikett oder Teller von oben · Für den Vergleich eine gewogene Portion mit ins Bild nehmen."
            : "Label or plate from above · Include a weighed portion for comparison."
          tip.numberOfLines = 0
          tip.textAlignment = .center
          tip.font = .preferredFont(forTextStyle: .footnote)
          tip.textColor = .white
          tip.backgroundColor = UIColor.black.withAlphaComponent(0.65)
          tip.translatesAutoresizingMaskIntoConstraints = false
          overlay.addSubview(tip)
          NSLayoutConstraint.activate([
            tip.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            tip.widthAnchor.constraint(equalTo: overlay.widthAnchor, multiplier: 0.88),
            tip.topAnchor.constraint(equalTo: overlay.topAnchor, constant: 100),
          ])
          picker.cameraOverlayView = overlay
          host.present(picker, animated: true)
        }
      }
    }
  }

  private func finish(_ value: Any?) {
    let result = completion
    completion = nil
    presenter = nil
    result?(value)
  }

  private func fail(_ code: String) {
    finish(FlutterError(code: code, message: nil, details: nil))
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true) { self.finish(nil) }
  }

  func imagePickerController(_ picker: UIImagePickerController,
                             didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
    guard let image = info[.originalImage] as? UIImage else {
      picker.dismiss(animated: true) { self.fail("image") }
      return
    }
    picker.dismiss(animated: true) {
      DispatchQueue.global(qos: .userInitiated).async {
        autoreleasepool {
          // Redraw at bounded size to normalize camera orientation and strip metadata.
          let scale = min(1, 1280 / max(1, max(image.size.width, image.size.height)))
          let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
          let format = UIGraphicsImageRendererFormat()
          format.scale = 1
          let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
          }
          guard let cg = small.cgImage else {
            DispatchQueue.main.async { self.fail("image") }
            return
          }
          let preview = small.jpegData(compressionQuality: 0.8)
          let labels = VNClassifyImageRequest()
          let text = VNRecognizeTextRequest()
          text.recognitionLanguages = ["de-DE", "en-US"]
          text.recognitionLevel = .accurate
          do {
            try VNImageRequestHandler(cgImage: cg).perform([text, labels])
            let candidates = (labels.results ?? []).filter { $0.confidence >= 0.35 }
              .prefix(10).map { $0.identifier }
            let recognized = (text.results ?? []).compactMap { $0.topCandidates(1).first }
            let lines = recognized.filter { $0.confidence >= 0.5 }.prefix(12).map { $0.string }
            // Amounts often appear near the bottom of the label. Require a
            // stronger OCR candidate, still subject to explicit user review.
            let amounts = recognized.filter { $0.confidence >= 0.85 }.prefix(32).map { $0.string }
            DispatchQueue.main.async {
              var payload: [String: Any] = ["labels": candidates, "text": lines, "amountText": amounts]
              if let preview = preview { payload["preview"] = FlutterStandardTypedData(bytes: preview) }
              self.finish(payload)
            }
          } catch {
            // Manual naming and tracing do not depend on recognition.
            DispatchQueue.main.async {
              guard let preview = preview else { self.fail("vision"); return }
              self.finish(["preview": FlutterStandardTypedData(bytes: preview)])
            }
          }
        }
      }
    }
  }
}

/// One selected image only. No library authorization, image persistence or
/// upload. Vision boxes let the app disambiguate chart ticks from readings.
private final class WhoopScreenshot: NSObject, PHPickerViewControllerDelegate {
  private var completion: FlutterResult?

  static func register(messenger: FlutterBinaryMessenger, presenter: @escaping () -> UIViewController?) {
    let reader = WhoopScreenshot()
    let channel = FlutterMethodChannel(name: "openstrap/whoop_screenshot", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "pick" else { result(FlutterMethodNotImplemented); return }
      guard reader.completion == nil, let host = presenter(), host.viewIfLoaded?.window != nil,
            host.presentedViewController == nil, UIApplication.shared.applicationState == .active else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      var config = PHPickerConfiguration()
      config.filter = .images
      config.selectionLimit = 1
      let picker = PHPickerViewController(configuration: config)
      reader.completion = result
      picker.delegate = reader
      host.present(picker, animated: true)
    }
  }

  private func finish(_ value: Any?) {
    DispatchQueue.main.async {
      let result = self.completion
      self.completion = nil
      result?(value)
    }
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true) {
      guard let item = results.first?.itemProvider else { self.finish(nil); return }
      item.loadFileRepresentation(forTypeIdentifier: "public.image") { url, _ in
        guard let url = url, let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3200,
              ] as CFDictionary) else {
          self.finish(FlutterError(code: "image", message: nil, details: nil))
          return
        }
        let text = VNRecognizeTextRequest()
        text.recognitionLanguages = ["de-DE", "en-US"]
        text.recognitionLevel = .accurate
        text.usesLanguageCorrection = false
        do {
          try VNImageRequestHandler(cgImage: image).perform([text])
          let boxes = (text.results ?? []).prefix(200).compactMap { row -> [Any]? in
            guard let line = row.topCandidates(1).first, line.confidence >= 0.5 else { return nil }
            return [line.string, Double(row.boundingBox.midX), Double(1 - row.boundingBox.midY)]
          }
          self.finish(boxes)
        } catch {
          self.finish(FlutterError(code: "vision", message: nil, details: nil))
        }
      }
    }
  }
}
