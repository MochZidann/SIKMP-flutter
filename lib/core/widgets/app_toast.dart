import 'dart:async';
import 'package:flutter/material.dart';

enum AppToastType { added, updated, deleted, info, error }

/// Notifikasi floating dark pill yang tampil di bagian atas (di bawah navbar/AppBar)
/// dengan animasi slide-down, scale, dan fade yang halus.
class AppToast {
  AppToast._();

  static OverlayEntry? _activeEntry;

  static void added(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    show(
      context,
      message: message,
      type: AppToastType.added,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void updated(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    show(
      context,
      message: message,
      type: AppToastType.updated,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void deleted(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    show(
      context,
      message: message,
      type: AppToastType.deleted,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void error(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    show(
      context,
      message: message,
      type: AppToastType.error,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void _removeActive() {
    _activeEntry?.remove();
    _activeEntry = null;
  }

  static void show(
    BuildContext context, {
    required String message,
    AppToastType type = AppToastType.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _removeActive();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _TopToastOverlay(
        message: message,
        type: type,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: duration,
        onDismissed: () {
          if (_activeEntry == entry) {
            _removeActive();
          } else {
            entry.remove();
          }
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);
  }
}

class _TopToastOverlay extends StatefulWidget {
  final String message;
  final AppToastType type;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final VoidCallback onDismissed;

  const _TopToastOverlay({
    required this.message,
    required this.type,
    this.actionLabel,
    this.onAction,
    required this.duration,
    required this.onDismissed,
  });

  @override
  State<_TopToastOverlay> createState() => _TopToastOverlayState();
}

class _TopToastOverlayState extends State<_TopToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _scaleAnim;
  Timer? _timer;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 200),
    );

    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0.0, -0.38),
      end: Offset.zero,
    ).animate(curved);
    _scaleAnim = Tween<double>(begin: 0.94, end: 1.0).animate(curved);

    _controller.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    _timer?.cancel();
    await _controller.reverse();
    if (mounted) {
      widget.onDismissed();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color badgeBg;
    final Color badgeIconColor;
    final IconData iconData;

    switch (widget.type) {
      case AppToastType.added:
        badgeBg = const Color(0xFFBBF7D0);
        badgeIconColor = const Color(0xFF14532D);
        iconData = Icons.check_rounded;
        break;
      case AppToastType.updated:
        badgeBg = const Color(0xFFBFDBFE);
        badgeIconColor = const Color(0xFF1E3A8A);
        iconData = Icons.edit_rounded;
        break;
      case AppToastType.deleted:
        badgeBg = const Color(0xFFFECACA);
        badgeIconColor = const Color(0xFF7F1D1D);
        iconData = Icons.delete_outline_rounded;
        break;
      case AppToastType.error:
        badgeBg = const Color(0xFFFECACA);
        badgeIconColor = const Color(0xFF7F1D1D);
        iconData = Icons.close_rounded;
        break;
      case AppToastType.info:
        badgeBg = const Color(0xFFE2E8F0);
        badgeIconColor = const Color(0xFF0F172A);
        iconData = Icons.info_outline_rounded;
        break;
    }

    // Tepat di atas di bawah navbar / AppBar
    final topOffset = MediaQuery.of(context).padding.top + kToolbarHeight + 8;

    return Positioned(
      top: topOffset,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: ScaleTransition(
              scale: _scaleAnim,
              child: Dismissible(
                key: const ValueKey('app_top_toast'),
                direction: DismissDirection.up,
                onDismissed: (_) {
                  _timer?.cancel();
                  widget.onDismissed();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF282A2F),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(iconData, size: 15, color: badgeIconColor),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.message,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            height: 1.25,
                          ),
                        ),
                      ),
                      if (widget.actionLabel != null && widget.onAction != null) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            _dismiss();
                            widget.onAction!();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Text(
                              widget.actionLabel!,
                              style: const TextStyle(
                                color: Color(0xFF93C5FD),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
