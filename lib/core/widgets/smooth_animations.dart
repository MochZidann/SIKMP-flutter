import 'package:flutter/material.dart';

/// Builder transisi halaman global yang cepat dan halus tanpa offscreen saveLayer.
class SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmoothPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.06, 0.0),
        end: Offset.zero,
      ).animate(curved),
      child: child,
    );
  }
}

/// Pengganti IndexedStack yang instan tanpa delay/kedip putih, mempertahankan
/// state & GlobalKey tiap tab sambil menonaktifkan Ticker pada tab tersembunyi.
class SmoothIndexedStack extends StatelessWidget {
  final int index;
  final List<Widget> children;

  const SmoothIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: index,
      children: List<Widget>.generate(children.length, (i) {
        return TickerMode(
          enabled: i == index,
          child: RepaintBoundary(
            child: children[i],
          ),
        );
      }),
    );
  }
}

/// Feedback skala sentuhan yang halus untuk kartu & tombol interaktif.
class SmoothTapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  const SmoothTapScale({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.97,
  });

  @override
  State<SmoothTapScale> createState() => _SmoothTapScaleState();
}

class _SmoothTapScaleState extends State<SmoothTapScale> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (widget.onTap == null || _isPressed == value) return;
    setState(() => _isPressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) {
      return widget.child;
    }

    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _isPressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Animasi masuk ringan (fade + slide naik halus) tanpa AnimationController terpisah.
class SmoothEntrance extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final double offsetY;

  const SmoothEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 260),
    this.offsetY = 12,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: duration,
        curve: Curves.easeOutCubic,
        child: child,
        builder: (context, value, child) {
          return Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, (1.0 - value) * offsetY),
              child: child,
            ),
          );
        },
      ),
    );
  }
}
