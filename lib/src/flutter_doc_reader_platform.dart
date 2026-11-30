import 'package:flutter/services.dart';

import 'models.dart';

/// Native document scanning and live recognition API.
class FlutterDocReader {
  FlutterDocReader._();
  static const MethodChannel _methods = MethodChannel('flutter_doc_reader/methods');
  static const EventChannel _events = EventChannel('flutter_doc_reader/events');
  static Stream<LiveScanEvent>? _liveEvents;

  /// Opens the platform document scanner. Returns null when the user cancels.
  static Future<DocumentScanResult?> scanDocument([
    DocumentScanOptions options = const DocumentScanOptions(),
  ]) async {
    final result = await _methods.invokeMapMethod<Object?, Object?>(
      'scanDocument', options.toMap(),
    );
    return result == null ? null : DocumentScanResult.fromMap(result);
  }

  /// Starts live recognition and returns its event stream. Call [LiveScanSession.stop]
  /// to dismiss the native camera UI and release the camera.
  static Future<LiveScanSession> startLiveScan([
    LiveScanOptions options = const LiveScanOptions(),
  ]) async {
    final sessionId = await _methods.invokeMethod<String>(
      'startLiveScan', options.toMap(),
    );
    if (sessionId == null) throw const PlatformException(code: 'unavailable');
    final events = _liveEvents ??= _events.receiveBroadcastStream().map((event) {
      return LiveScanEvent.fromMap(Map<Object?, Object?>.from(event as Map));
    });
    return LiveScanSession._(sessionId, events);
  }
}

/// Handle for a running live scan session.
class LiveScanSession {
  LiveScanSession._(this.id, this.events);
  final String id;
  final Stream<LiveScanEvent> events;
  bool _stopped = false;
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    await const MethodChannel('flutter_doc_reader/methods')
        .invokeMethod<void>('stopLiveScan', {'sessionId': id});
  }
}
