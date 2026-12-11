package com.example.flutter_kop

import android.app.Activity
import android.content.Context
import android.print.PrintAttributes
import android.print.PrintManager
import android.view.View
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class ReceiptWebViewFactory(
    private val messenger: BinaryMessenger,
    private val activity: Activity
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val creationParams = args as? Map<String, Any?>
        return ReceiptWebViewPlatformView(activity, viewId, creationParams, messenger)
    }
}

class ReceiptWebViewPlatformView(
    private val activity: Activity,
    viewId: Int,
    creationParams: Map<String, Any?>?,
    messenger: BinaryMessenger
) : PlatformView, MethodChannel.MethodCallHandler {

    private val webView: WebView = WebView(activity)
    private val channel: MethodChannel = MethodChannel(messenger, "kopdes/receipt_webview_$viewId")

    init {
        channel.setMethodCallHandler(this)

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            loadWithOverviewMode = true
            useWideViewPort = true
            builtInZoomControls = true
            displayZoomControls = false
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                channel.invokeMethod("onProgressChanged", mapOf("progress" to newProgress))
            }
        }

        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                channel.invokeMethod("onPageFinished", mapOf("url" to (url ?: "")))
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?
            ) {
                if (request?.isForMainFrame == true) {
                    val desc = error?.description?.toString() ?: "Gagal memuat halaman struk"
                    channel.invokeMethod("onReceivedError", mapOf("message" to desc))
                }
            }
        }

        val initialUrl = creationParams?.get("url") as? String
        if (!initialUrl.isNullOrBlank()) {
            webView.loadUrl(initialUrl)
        }
    }

    override fun getView(): View = webView

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "loadUrl" -> {
                val url = call.argument<String>("url")
                if (!url.isNullOrBlank()) {
                    webView.loadUrl(url)
                    result.success(true)
                } else {
                    result.error("INVALID_URL", "URL struk tidak valid", null)
                }
            }
            "reload" -> {
                webView.reload()
                result.success(true)
            }
            "print" -> {
                val jobName = call.argument<String>("jobName") ?: "Struk Koperasi"
                try {
                    val printManager = activity.getSystemService(Context.PRINT_SERVICE) as? PrintManager
                    if (printManager == null) {
                        result.error("PRINT_UNAVAILABLE", "Layanan cetak Android tidak tersedia", null)
                        return
                    }
                    val printAdapter = webView.createPrintDocumentAdapter(jobName)
                    printManager.print(jobName, printAdapter, PrintAttributes.Builder().build())
                    result.success(true)
                } catch (e: Exception) {
                    result.error("PRINT_FAILED", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    override fun dispose() {
        channel.setMethodCallHandler(null)
        webView.stopLoading()
        webView.destroy()
    }
}
