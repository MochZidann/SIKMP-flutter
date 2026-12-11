import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/api_config.dart';

/// Halaman pratinjau & cetak struk transaksi berbasis Android WebView + PrintManager.
class ReceiptWebViewPage extends StatefulWidget {
  final String transactionId;
  final int? amountPaid;

  const ReceiptWebViewPage({
    super.key,
    required this.transactionId,
    this.amountPaid,
  });

  static Future<void> open(
    BuildContext context, {
    required String transactionId,
    int? amountPaid,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReceiptWebViewPage(
          transactionId: transactionId,
          amountPaid: amountPaid,
        ),
      ),
    );
  }

  @override
  State<ReceiptWebViewPage> createState() => _ReceiptWebViewPageState();
}

class _ReceiptWebViewPageState extends State<ReceiptWebViewPage> {
  static const String _viewType = 'kopdes/receipt_webview';

  MethodChannel? _channel;
  int _paperMm = 80;
  int _progress = 0;
  String? _errorMessage;
  bool _isPrinting = false;

  String get _receiptUrl {
    final base = '${ApiConfig.posUrl}/receipt/${Uri.encodeComponent(widget.transactionId)}';
    final uri = Uri.parse(base).replace(
      queryParameters: {
        'paper': _paperMm.toString(),
        if (widget.amountPaid != null) 'amountPaid': widget.amountPaid.toString(),
      },
    );
    return uri.toString();
  }

  void _onPlatformViewCreated(int viewId) {
    final channel = MethodChannel('kopdes/receipt_webview_$viewId');
    channel.setMethodCallHandler((call) async {
      if (!mounted) return;
      switch (call.method) {
        case 'onProgressChanged':
          final args = call.arguments as Map?;
          final prog = (args?['progress'] as num?)?.toInt() ?? 0;
          setState(() => _progress = prog);
          break;
        case 'onPageFinished':
          setState(() {
            _progress = 100;
          });
          break;
        case 'onReceivedError':
          final args = call.arguments as Map?;
          setState(() {
            _progress = 100;
            _errorMessage = args?['message']?.toString() ?? 'Gagal memuat pratinjau struk.';
          });
          break;
      }
    });
    _channel = channel;
  }

  Future<void> _reloadWithPaper(int paperMm) async {
    setState(() {
      _paperMm = paperMm;
      _errorMessage = null;
      _progress = 10;
    });
    await _channel?.invokeMethod('loadUrl', {'url': _receiptUrl});
  }

  Future<void> _reload() async {
    setState(() {
      _errorMessage = null;
      _progress = 10;
    });
    await _channel?.invokeMethod('reload');
  }

  Future<void> _triggerPrint() async {
    if (_channel == null || _isPrinting) return;
    setState(() => _isPrinting = true);
    try {
      await _channel!.invokeMethod('print', {
        'jobName': 'Struk_${widget.transactionId}',
      });
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mencetak struk: ${e.message ?? e.code}'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return Scaffold(
      backgroundColor: const Color(0xFFEEF1F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFD32F2F),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pratinjau Struk (WebView)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.transactionId,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (isAndroid)
            IconButton(
              tooltip: 'Muat Ulang',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _reload,
            ),
        ],
      ),
      body: Column(
        children: [
          if (_progress < 100 && isAndroid)
            LinearProgressIndicator(
              value: _progress > 0 ? _progress / 100.0 : null,
              minHeight: 3,
              backgroundColor: Colors.red.shade100,
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFD32F2F)),
            ),
          if (_errorMessage != null)
            Container(
              width: double.infinity,
              color: Colors.red.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: Colors.red.shade700, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(fontSize: 12, color: Colors.red.shade900),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _reloadWithPaper(_paperMm),
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: isAndroid
                ? AndroidView(
                    viewType: _viewType,
                    creationParams: {'url': _receiptUrl},
                    creationParamsCodec: const StandardMessageCodec(),
                    onPlatformViewCreated: _onPlatformViewCreated,
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.web_rounded, size: 48, color: Colors.grey),
                          const SizedBox(height: 12),
                          const Text(
                            'WebView Struk tersedia pada perangkat Android.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            _receiptUrl,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('58mm'),
                selected: _paperMm == 58,
                selectedColor: Colors.red.shade50,
                onSelected: isAndroid && _paperMm != 58
                    ? (_) => _reloadWithPaper(58)
                    : null,
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('80mm'),
                selected: _paperMm == 80,
                selectedColor: Colors.red.shade50,
                onSelected: isAndroid && _paperMm != 80
                    ? (_) => _reloadWithPaper(80)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isAndroid && !_isPrinting ? _triggerPrint : null,
                  icon: _isPrinting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.print_rounded, size: 18),
                  label: Text(_isPrinting ? 'Menyiapkan...' : 'Cetak / Simpan PDF'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD32F2F),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
