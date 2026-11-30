import Flutter
import UIKit
import VisionKit
import Vision

public class FlutterDocReaderPlugin: NSObject, FlutterPlugin, FlutterStreamHandler, VNDocumentCameraViewControllerDelegate, DataScannerViewControllerDelegate {
  private var method: FlutterMethodChannel!
  private var eventSink: FlutterEventSink?
  private var scanResult: FlutterResult?
  private var scanOptions: [String: Any] = [:]
  private var liveController: DataScannerViewController?
  private var liveSessionId: String?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FlutterDocReaderPlugin()
    instance.method = FlutterMethodChannel(name: "flutter_doc_reader/methods", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: instance.method)
    let events = FlutterEventChannel(name: "flutter_doc_reader/events", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }
  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "scanDocument": scan(call.arguments as? [String: Any] ?? [:], result)
    case "startLiveScan":
      let options = call.arguments as? [String: Any] ?? [:]
      Task { @MainActor in self.startLive(options, result) }
    case "stopLiveScan":
      Task { @MainActor in self.stopLive(); result(nil) }
    default: result(FlutterMethodNotImplemented)
    }
  }
  private func presenter() -> UIViewController? {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
  }
  private func scan(_ options: [String: Any], _ result: @escaping FlutterResult) {
    guard let presenter = presenter() else { result(FlutterError(code: "unavailable", message: "No foreground view controller", details: nil)); return }
    guard VNDocumentCameraViewController.isSupported else { result(FlutterError(code: "scanner_unavailable", message: "Document camera unavailable", details: nil)); return }
    let controller = VNDocumentCameraViewController(); controller.delegate = self
    scanOptions = options; wantsPdf = options["exportPdf"] as? Bool ?? false
    scanResult = result; presenter.present(controller, animated: true)
  }
  public func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { controller.dismiss(animated: true); scanResult?(nil); scanResult = nil }
  public func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
    controller.dismiss(animated: true); scanResult?(FlutterError(code: "scan_failed", message: error.localizedDescription, details: nil)); scanResult = nil
  }
  public func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
    do {
      let dir = FileManager.default.temporaryDirectory.appendingPathComponent("flutter_doc_reader", isDirectory: true)
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      var paths: [String] = []; var images: [UIImage] = []
      let requestedLimit = scanOptions["pageLimit"] as? Int ?? 0
      let pageCount = requestedLimit > 0 ? min(requestedLimit, scan.pageCount) : scan.pageCount
      let quality = Double(scanOptions["imageQuality"] as? Int ?? 100) / 100.0
      for index in 0..<pageCount {
        let image = scan.imageOfPage(at: index); images.append(image)
        let isPng = scanOptions["imageFormat"] as? String == "png"
        guard let data = isPng ? image.pngData() : image.jpegData(compressionQuality: quality) else { continue }
        let url = dir.appendingPathComponent("scan_\(UUID().uuidString)_\(index).\(isPng ? "png" : "jpg")")
        try data.write(to: url); paths.append(url.path)
      }
      var pdfPath: String? = nil
      // PDF export is controlled by arguments retained by the method; image pages are always returned.
      if wantsPdf {
        let url = dir.appendingPathComponent("scan_\(UUID().uuidString).pdf")
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        try renderer.writePDF(to: url) { context in
          for image in images { context.beginPage(); image.draw(in: bounds) }
        }
        pdfPath = url.path
      }
      controller.dismiss(animated: true); scanResult?(["pages": paths, "pdfPath": pdfPath]); scanResult = nil
    } catch { controller.dismiss(animated: true); scanResult?(FlutterError(code: "scan_failed", message: error.localizedDescription, details: nil)); scanResult = nil }
  }
  private var wantsPdf = false
  @MainActor
  private func startLive(_ options: [String: Any], _ result: @escaping FlutterResult) {
    guard DataScannerViewController.isSupported, DataScannerViewController.isAvailable else { result(FlutterError(code: "scanner_unavailable", message: "Live text scanner unavailable on this device", details: nil)); return }
    guard let presenter = presenter() else { result(FlutterError(code: "unavailable", message: "No foreground view controller", details: nil)); return }
    var types: Set<DataScannerViewController.RecognizedDataType> = []
    if options["recognizeText"] as? Bool ?? true { types.insert(.text()) }
    if options["recognizeBarcodes"] as? Bool ?? true { types.insert(.barcode()) }
    guard !types.isEmpty else { result(FlutterError(code: "invalid_options", message: "Select text or barcode recognition", details: nil)); return }
    let scanner = DataScannerViewController(recognizedDataTypes: types, qualityLevel: .balanced, isGuidanceEnabled: true, isHighlightingEnabled: true)
    liveController = scanner; liveSessionId = UUID().uuidString; scanner.delegate = self
    presenter.present(scanner, animated: true) { do { try scanner.startScanning(); result(self.liveSessionId) } catch { self.liveController = nil; result(FlutterError(code: "permission_denied", message: error.localizedDescription, details: nil)) } }
  }
  @MainActor
  private func stopLive() { liveController?.stopScanning(); liveController?.dismiss(animated: true); liveController = nil; liveSessionId = nil; eventSink?(FlutterEndOfEventStream); eventSink = nil }
  public func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { emit(addedItems, in: dataScanner.view.bounds.size) }
  public func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) { emit(updatedItems, in: dataScanner.view.bounds.size) }
  // Bounds are view points; normalize to 0...1 so they match the Dart/Android contract.
  private func emit(_ items: [RecognizedItem], in size: CGSize) {
    for item in items {
      let box = item.bounds
      let xs = [box.topLeft.x, box.topRight.x, box.bottomLeft.x, box.bottomRight.x]
      let ys = [box.topLeft.y, box.topRight.y, box.bottomLeft.y, box.bottomRight.y]
      let w = max(size.width, 1), h = max(size.height, 1)
      let bounds = [
        Double((xs.min() ?? 0) / w), Double((ys.min() ?? 0) / h),
        Double((xs.max() ?? 0) / w), Double((ys.max() ?? 0) / h),
      ]
      switch item {
      case .text(let text): eventSink?(["kind": "text", "value": text.transcript, "bounds": bounds])
      case .barcode(let code): if let value = code.payloadStringValue { eventSink?(["kind": "barcode", "value": value, "bounds": bounds, "format": "unknown"]) }
      @unknown default: break
      }
    }
  }
  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? { eventSink = events; return nil }
  public func onCancel(withArguments arguments: Any?) -> FlutterError? { eventSink = nil; return nil }
}
