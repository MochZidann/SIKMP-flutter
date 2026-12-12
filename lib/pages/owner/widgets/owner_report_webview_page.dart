import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Halaman pratinjau & cetak laporan Owner berbasis Android WebView + PrintManager.
class OwnerReportWebViewPage extends StatefulWidget {
  final String reportUrl;
  final String title;
  final String subtitle;
  final String printJobName;

  const OwnerReportWebViewPage({
    super.key,
    required this.reportUrl,
    required this.title,
    required this.subtitle,
    this.printJobName = 'Laporan_Penjualan_Owner',
  });

  static Future<void> open(
    BuildContext context, {
    required String reportUrl,
    required String title,
    required String subtitle,
    String printJobName = 'Laporan_Penjualan_Owner',
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OwnerReportWebViewPage(
          reportUrl: reportUrl,
          title: title,
          subtitle: subtitle,
          printJobName: printJobName,
        ),
      ),
    );
  }

  @override
  State<OwnerReportWebViewPage> createState() => _OwnerReportWebViewPageState();
}

class _OwnerReportWebViewPageState extends State<OwnerReportWebViewPage> {
  static const String _viewType = 'kopdes/receipt_webview';
  static const Color _ownerTeal = Color(0xFF00796B);

  MethodChannel? _channel;
  int _progress = 0;
  String? _errorMessage;
  bool _isPrinting = false;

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
          setState(() => _progress = 100);
          break;
        case 'onReceivedError':
          final args = call.arguments as Map?;
          setState(() {
            _progress = 100;
            _errorMessage =
                args?['message']?.toString() ?? 'Gagal memuat pratinjau laporan.';
          });
          break;
      }
    });
    _channel = channel;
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
        'jobName': widget.printJobName,
      });
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mencetak laporan: ${e.message ?? e.code}'),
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
      backgroundColor: const Color(0xFFEEF2F6),
      appBar: AppBar(
        backgroundColor: _ownerTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.subtitle,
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
              backgroundColor: const Color(0xFFB2DFDB),
              valueColor: const AlwaysStoppedAnimation<Color>(_ownerTeal),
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
                    onPressed: _reload,
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: isAndroid
                ? AndroidView(
                    viewType: _viewType,
                    creationParams: {'url': widget.reportUrl},
                    creationParamsCodec: const StandardMessageCodec(),
                    onPlatformViewCreated: _onPlatformViewCreated,
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.print_rounded, size: 48, color: Colors.grey),
                          const SizedBox(height: 12),
                          const Text(
                            'Pratinjau & cetak laporan tersedia pada perangkat Android.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            widget.reportUrl,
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
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isAndroid && !_isPrinting ? _triggerPrint : null,
              icon: _isPrinting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.print_rounded, size: 18),
              label: Text(_isPrinting ? 'Menyiapkan Cetak...' : 'Cetak / Simpan PDF'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _ownerTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
