package dev.flutterdocreader.flutter_doc_reader

import android.app.Activity
import android.content.Intent
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.File

/** Flutter plugin entry point. */
class FlutterDocReaderPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler, PluginRegistry.ActivityResultListener {
    private lateinit var methods: MethodChannel
    private lateinit var events: EventChannel
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pending: MethodChannel.Result? = null
    private var eventSink: EventChannel.EventSink? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods = MethodChannel(binding.binaryMessenger, "flutter_doc_reader/methods")
        events = EventChannel(binding.binaryMessenger, "flutter_doc_reader/events")
        methods.setMethodCallHandler(this); events.setStreamHandler(this)
    }
    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addActivityResultListener(this)
    }
    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        activity = null
    }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scanDocument" -> scan(call, result)
            "startLiveScan" -> {
                val host = activity ?: run { result.error("unavailable", "No foreground activity", null); return }
                val id = java.util.UUID.randomUUID().toString()
                LiveScanActivity.sink = eventSink
                LiveScanActivity.sessionId = id
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                LiveScanActivity.recognizeText = args["recognizeText"] as? Boolean ?: true
                LiveScanActivity.recognizeBarcodes = args["recognizeBarcodes"] as? Boolean ?: true
                LiveScanActivity.barcodeFormats = (args["barcodeFormats"] as? List<*>)?.mapNotNull { it as? String } ?: emptyList()
                host.startActivity(Intent(host, LiveScanActivity::class.java))
                result.success(id)
            }
            "stopLiveScan" -> { LiveScanActivity.current?.finish(); result.success(null) }
            else -> result.notImplemented()
        }
    }
    private fun scan(call: MethodCall, result: MethodChannel.Result) {
        val host = activity ?: run { result.error("unavailable", "No foreground activity", null); return }
        if (pending != null) { result.error("busy", "A scan is already active", null); return }
        val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
        val mode = when (args["androidScannerMode"] as? String) {
            "base" -> GmsDocumentScanningOptions.SCANNER_MODE_BASE
            "baseWithFilter" -> GmsDocumentScanningOptions.SCANNER_MODE_BASE_WITH_FILTER
            else -> GmsDocumentScanningOptions.SCANNER_MODE_FULL
        }
        pendingOptionsPdf = args["exportPdf"] as? Boolean ?: false
        val formats = if (pendingOptionsPdf) intArrayOf(GmsDocumentScanningOptions.RESULT_FORMAT_JPEG, GmsDocumentScanningOptions.RESULT_FORMAT_PDF)
            else intArrayOf(GmsDocumentScanningOptions.RESULT_FORMAT_JPEG)
        val optionsBuilder = GmsDocumentScanningOptions.Builder()
            .setScannerMode(mode)
            .setGalleryImportAllowed(args["galleryImport"] as? Boolean ?: true)
            .setResultFormats(formats[0], *formats.drop(1).toIntArray())
        val pageLimit = (args["pageLimit"] as? Number)?.toInt() ?: 0
        if (pageLimit > 0) {
            optionsBuilder.setPageLimit(pageLimit)
        }
        val options = optionsBuilder.build()
        pending = result
        GmsDocumentScanning.getClient(options).getStartScanIntent(host)
            .addOnSuccessListener { intentSender ->
                try {
                    host.startIntentSenderForResult(intentSender, REQUEST_CODE_SCAN, null, 0, 0, 0)
                } catch (e: Exception) {
                    finishError("unavailable", e.message ?: "Cannot launch scanner")
                }
            }
            .addOnFailureListener { finishError("scanner_unavailable", it.message ?: "Document scanner unavailable") }
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE_SCAN) return false
        onScanResult(resultCode, data)
        return true
    }
    private fun onScanResult(resultCode: Int, data: Intent?) {
        val reply = pending ?: return
        if (resultCode == Activity.RESULT_CANCELED) { pending = null; reply.success(null); return }
        if (resultCode != Activity.RESULT_OK) { finishError("scan_failed", "Document scan failed"); return }
        try {
            val intentData = data ?: throw IllegalStateException("Missing scan result")
            val scanResult = GmsDocumentScanningResult.fromActivityResultIntent(intentData)
            val uri = scanResult?.pages?.map { it.imageUri } ?: emptyList()
            val context = activity ?: throw IllegalStateException("Activity detached")
            val dir = File(context.cacheDir, "flutter_doc_reader").apply { mkdirs() }
            val paths = uri.mapIndexed { index, source ->
                val ext = if (source.toString().endsWith(".png")) "png" else "jpg"
                val out = File(dir, "scan_${System.currentTimeMillis()}_$index.$ext")
                context.contentResolver.openInputStream(source).use { input -> out.outputStream().use { output -> input?.copyTo(output) ?: throw IllegalStateException("Unreadable scan page") } }
                out.absolutePath
            }
            // Google Play services returns a PDF URI when PDF was requested; copy it into app cache.
            val pdfUri = scanResult?.pdf?.uri
            val pdfPath = if ((pendingOptionsPdf) && pdfUri != null) {
                val out = File(dir, "scan_${System.currentTimeMillis()}.pdf")
                context.contentResolver.openInputStream(pdfUri).use { input -> out.outputStream().use { output -> input?.copyTo(output) ?: throw IllegalStateException("Unreadable scan PDF") } }
                out.absolutePath
            } else null
            pending = null
            reply.success(mapOf("pages" to paths, "pdfPath" to pdfPath))
        } catch (e: Exception) { finishError("scan_failed", e.message ?: "Could not copy scan files") }
    }
    private var pendingOptionsPdf = false
    private fun finishError(code: String, message: String) { pending?.error(code, message, null); pending = null }
    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { eventSink = events; LiveScanActivity.sink = events }
    override fun onCancel(arguments: Any?) { eventSink = null }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) { methods.setMethodCallHandler(null); events.setStreamHandler(null) }

    companion object {
        private const val REQUEST_CODE_SCAN = 4091
    }
}
