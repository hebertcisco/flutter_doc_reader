import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_doc_reader/flutter_doc_reader.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatefulWidget {
  const ExampleApp({super.key});
  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  String status = 'Ready';
  LiveScanSession? session;
  StreamSubscription<LiveScanEvent>? subscription;

  Future<void> scan({required bool pdf}) async {
    try {
      final result = await FlutterDocReader.scanDocument(
        DocumentScanOptions(pageLimit: 10, exportPdf: pdf),
      );
      setState(() => status = result == null
          ? 'Document scan cancelled'
          : '${result.pageCount} pages\n${result.pages.join('\n')}\nPDF: ${result.pdfPath ?? 'not requested'}');
    } on PlatformException catch (error) {
      setState(() => status = '${error.code}: ${error.message}');
    }
  }

  Future<void> startLive() async {
    try {
      session = await FlutterDocReader.startLiveScan();
      subscription = session!.events.listen((event) => setState(() => status = '${event.kind}: ${event.value}'));
      setState(() => status = 'Live scanner started');
    } on PlatformException catch (error) {
      setState(() => status = '${error.code}: ${error.message}');
    }
  }

  Future<void> stopLive() async {
    await session?.stop();
    await subscription?.cancel();
    session = null;
    subscription = null;
    setState(() => status = 'Live scanner stopped');
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      appBar: AppBar(title: const Text('Document reader example')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ElevatedButton(onPressed: () => scan(pdf: false), child: const Text('Scan pages')),
          ElevatedButton(onPressed: () => scan(pdf: true), child: const Text('Scan pages and PDF')),
          ElevatedButton(onPressed: startLive, child: const Text('Start live text and code scan')),
          ElevatedButton(onPressed: stopLive, child: const Text('Stop live scan')),
          const SizedBox(height: 20),
          Expanded(child: SingleChildScrollView(child: Text(status))),
        ]),
      ),
    ),
  );
}
