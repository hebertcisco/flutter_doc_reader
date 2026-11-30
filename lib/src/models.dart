/// Android scanner UI selection.
enum AndroidScannerMode { full, base, baseWithFilter }

/// Document scan options.
class DocumentScanOptions {
  const DocumentScanOptions({
    this.pageLimit = 0,
    this.galleryImport = true,
    this.androidScannerMode = AndroidScannerMode.full,
    this.imageFormat = 'jpg',
    this.imageQuality = 100,
    this.exportPdf = false,
  }) : assert(pageLimit >= 0),
       assert(imageQuality >= 0 && imageQuality <= 100),
       assert(imageFormat == 'jpg' || imageFormat == 'png');

  /// Zero means no page limit.
  final int pageLimit;
  final bool galleryImport;
  final AndroidScannerMode androidScannerMode;
  final String imageFormat;
  final int imageQuality;
  final bool exportPdf;

  Map<String, Object?> toMap() => {
    'pageLimit': pageLimit,
    'galleryImport': galleryImport,
    'androidScannerMode': androidScannerMode.name,
    'imageFormat': imageFormat,
    'imageQuality': imageQuality,
    'exportPdf': exportPdf,
  };
}

/// Paths to copied temporary scan files.
class DocumentScanResult {
  const DocumentScanResult({required this.pages, this.pdfPath})
    : assert(pdfPath == null || pdfPath != '');
  final List<String> pages;
  final String? pdfPath;
  int get pageCount => pages.length;

  factory DocumentScanResult.fromMap(Map<Object?, Object?> map) =>
      DocumentScanResult(
        pages: List<String>.from(map['pages'] as List? ?? const []),
        pdfPath: map['pdfPath'] as String?,
      );
}

/// Kinds of live recognition events.
enum LiveScanKind { text, barcode }

/// A recognized item and its normalized image-space bounds, when known.
class LiveScanEvent {
  const LiveScanEvent({
    required this.kind,
    required this.value,
    this.bounds,
    this.format,
  });
  final LiveScanKind kind;
  final String value;
  /// Normalized rectangle (left, top, right, bottom), each from 0 to 1.
  final List<double>? bounds;
  final String? format;

  factory LiveScanEvent.fromMap(Map<Object?, Object?> map) => LiveScanEvent(
    kind: map['kind'] == 'barcode' ? LiveScanKind.barcode : LiveScanKind.text,
    value: map['value'] as String? ?? '',
    bounds: (map['bounds'] as List?)?.cast<num>().map((n) => n.toDouble()).toList(),
    format: map['format'] as String?,
  );
}

/// Selects live recognition types and barcode formats.
class LiveScanOptions {
  const LiveScanOptions({
    this.recognizeText = true,
    this.recognizeBarcodes = true,
    this.barcodeFormats = const [],
  });
  final bool recognizeText;
  final bool recognizeBarcodes;
  /// ML Kit format names; empty means all formats. iOS currently recognizes all.
  final List<String> barcodeFormats;
  Map<String, Object?> toMap() => {
    'recognizeText': recognizeText,
    'recognizeBarcodes': recognizeBarcodes,
    'barcodeFormats': barcodeFormats,
  };
}
