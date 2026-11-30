import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_doc_reader/flutter_doc_reader.dart';

void main() {
  test('scan result parses pages, optional PDF and count', () {
    final result = DocumentScanResult.fromMap({
      'pages': ['/tmp/1.jpg', '/tmp/2.jpg'],
      'pdfPath': '/tmp/document.pdf',
    });
    expect(result.pages, ['/tmp/1.jpg', '/tmp/2.jpg']);
    expect(result.pageCount, 2);
    expect(result.pdfPath, '/tmp/document.pdf');
    expect(DocumentScanResult.fromMap({'pages': ['/tmp/a.jpg']}).pdfPath, isNull);
  });

  test('live events parse text, barcode and bounds', () {
    final text = LiveScanEvent.fromMap({'kind': 'text', 'value': 'hello', 'bounds': [0, 0.1, 1, 1]});
    final code = LiveScanEvent.fromMap({'kind': 'barcode', 'value': '123', 'format': 'qr'});
    expect(text.kind, LiveScanKind.text);
    expect(text.bounds, [0, 0.1, 1, 1]);
    expect(code.kind, LiveScanKind.barcode);
    expect(code.format, 'qr');
  });

  test('options serialize native arguments', () {
    expect(const DocumentScanOptions(pageLimit: 3, exportPdf: true).toMap()['pageLimit'], 3);
    expect(const LiveScanOptions(recognizeBarcodes: false).toMap()['recognizeBarcodes'], false);
  });

  test('platform errors retain their native error code', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('flutter_doc_reader/methods');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'scanner_unavailable', message: 'No scanner');
    });
    await expectLater(
      FlutterDocReader.scanDocument(),
      throwsA(isA<PlatformException>().having((error) => error.code, 'code', 'scanner_unavailable')),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
}
