# flutter_doc_reader

Flutter plugin for native document capture and live text/barcode recognition on Android and iOS.

## Requirements

- Flutter 3.19+ and Dart 3.3+
- Android API 21+; document scanning uses Google ML Kit Document Scanner through Google Play services. Its first launch may download scanner resources. The document scanner UI does not require your app to request camera permission.
- iOS 16+. Live recognition uses `DataScannerViewController` and requires a supported, available device.
- Live scanning requires Android `CAMERA` permission and `NSCameraUsageDescription` in the iOS app's `Info.plist`. Request camera authorization in your app before starting a live session.

## Document scanning

```dart
final result = await FlutterDocReader.scanDocument(
  const DocumentScanOptions(pageLimit: 10, exportPdf: true),
);
if (result != null) {
  print('${result.pageCount} pages: ${result.pages}');
  print('PDF: ${result.pdfPath}');
}
```

Cancel returns `null`. Image and PDF paths point to temporary files managed by the app; copy them to durable storage if they must outlive the app cache. Android's ML Kit scanner exports JPEG pages (the `imageFormat` option is honored on iOS; Android currently returns JPEG).

## Live recognition

```dart
final session = await FlutterDocReader.startLiveScan(
  const LiveScanOptions(recognizeText: true, recognizeBarcodes: true),
);
final subscription = session.events.listen((event) {
  print('${event.kind}: ${event.value}');
});
// When finished:
await session.stop();
await subscription.cancel();
```

An unsupported scanner raises `PlatformException(code: 'scanner_unavailable')`; permission and scan errors use identifiable `permission_denied` or `scan_failed` codes. Bounds are normalized coordinates when supplied by the native scanner.

## Example and validation

Run `cd example && flutter run`. Tests can be run with `flutter test`. Native scanner flows require physical devices or supported simulators; the Android document scanner also requires Google Play services.

## License

MIT. See [LICENSE](LICENSE).
