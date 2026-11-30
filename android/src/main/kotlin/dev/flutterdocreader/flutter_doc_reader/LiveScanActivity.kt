package dev.flutterdocreader.flutter_doc_reader

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.widget.FrameLayout
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.Executors

internal class LiveScanActivity : ComponentActivity() {
    companion object {
        @Volatile var sink: EventChannel.EventSink? = null
        @Volatile var current: LiveScanActivity? = null
        @Volatile var sessionId: String? = null
        @Volatile var recognizeText = true
        @Volatile var recognizeBarcodes = true
        @Volatile var barcodeFormats: List<String> = emptyList()
    }
    private val executor = Executors.newSingleThreadExecutor()
    private var previewView: PreviewView? = null
    private val permission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) bindCamera() else { sink?.error("permission_denied", "Camera permission denied", null); finish() }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        current = this
        val view = PreviewView(this)
        previewView = view
        setContentView(FrameLayout(this).apply { addView(view, FrameLayout.LayoutParams(-1, -1)) })
        if (!recognizeText && !recognizeBarcodes) { sink?.error("invalid_options", "Enable text or barcode recognition", null); finish(); return }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) bindCamera()
        else permission.launch(Manifest.permission.CAMERA)
    }

    private fun bindCamera() {
        val providerFuture = ProcessCameraProvider.getInstance(this)
        providerFuture.addListener({
            try {
                val provider = providerFuture.get()
                val preview = Preview.Builder().build().also { it.setSurfaceProvider(previewView?.surfaceProvider) }
                val analysis = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
                val text = if (recognizeText) TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) else null
                val formats = barcodeFormats.mapNotNull { when (it.uppercase()) {
                    "QR_CODE" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_QR_CODE
                    "EAN_13" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_EAN_13
                    "EAN_8" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_EAN_8
                    "CODE_128" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_CODE_128
                    "UPC_A" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_UPC_A
                    "UPC_E" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_UPC_E
                    "PDF_417" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_PDF417
                    "AZTEC" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_AZTEC
                    "DATA_MATRIX" -> com.google.mlkit.vision.barcode.common.Barcode.FORMAT_DATA_MATRIX
                    else -> null
                } }.toIntArray()
                val barcodeOptions = BarcodeScannerOptions.Builder().apply { if (formats.isNotEmpty()) setBarcodeFormats(formats[0], *formats.drop(1).toIntArray()) }.build()
                val barcode = if (recognizeBarcodes) BarcodeScanning.getClient(barcodeOptions) else null
                analysis.setAnalyzer(executor) { proxy ->
                    val media = proxy.image
                    if (media == null) { proxy.close(); return@setAnalyzer }
                    val image = InputImage.fromMediaImage(media, proxy.imageInfo.rotationDegrees)
                    var remaining = (if (text != null) 1 else 0) + (if (barcode != null) 1 else 0)
                    if (remaining == 0) proxy.close()
                    fun done() { synchronized(proxy) { remaining--; if (remaining <= 0) proxy.close() } }
                    text?.process(image)?.addOnSuccessListener { result ->
                        for (block in result.textBlocks) if (block.text.isNotBlank()) emit("text", block.text, block.boundingBox, null, proxy.width, proxy.height)
                    }?.addOnCompleteListener { done() }
                    barcode?.process(image)?.addOnSuccessListener { results ->
                        for (code in results) code.rawValue?.let { emit("barcode", it, code.boundingBox, code.format.toString(), proxy.width, proxy.height) }
                    }?.addOnCompleteListener { done() }
                }
                provider.unbindAll()
                provider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
            } catch (error: Exception) { sink?.error("scanner_unavailable", error.message, null); finish() }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun emit(kind: String, value: String, rect: android.graphics.Rect?, format: String?, width: Int, height: Int) {
        if (rect == null || width == 0 || height == 0) return
        sink?.success(mapOf("kind" to kind, "value" to value, "format" to format,
            "bounds" to listOf(rect.left.toDouble() / width, rect.top.toDouble() / height, rect.right.toDouble() / width, rect.bottom.toDouble() / height)))
    }
    override fun onDestroy() { if (current === this) current = null; executor.shutdown(); super.onDestroy() }
}
