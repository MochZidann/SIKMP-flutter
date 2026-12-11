package com.example.flutter_kop

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "kopdes/receipt_webview",
            ReceiptWebViewFactory(flutterEngine.dartExecutor.binaryMessenger, this)
        )
    }
}
