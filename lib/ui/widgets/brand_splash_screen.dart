import 'dart:async';

import 'package:flutter/material.dart';

import 'package:namida/core/branding.dart';

/// Animated splash shown after the native splash. Types [Branding.splashText]
/// one character at a time, then hands control back to the app.
class BrandSplashScreen extends StatefulWidget {
  final VoidCallback? onCompleted;

  const BrandSplashScreen({super.key, this.onCompleted});

  @override
  State<BrandSplashScreen> createState() => _BrandSplashScreenState();
}

class _BrandSplashScreenState extends State<BrandSplashScreen> {
  static const _background = Color(0xFF0B0B0F);
  static const _cursorColor = Color(0xFFFF6B35);

  int _visibleCharacters = 0;
  bool _showCursor = true;

  Timer? _typingTimer;
  Timer? _cursorTimer;
  Timer? _holdTimer;

  @override
  void initState() {
    super.initState();
    _cursorTimer = Timer.periodic(
      const Duration(milliseconds: 450),
      (_) {
        if (mounted) setState(() => _showCursor = !_showCursor);
      },
    );
    _typingTimer = Timer.periodic(
      Branding.splashCharacterDelay,
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_visibleCharacters < Branding.splashText.length) {
          setState(() => _visibleCharacters++);
        } else {
          timer.cancel();
          _holdTimer = Timer(Branding.splashHoldDuration, () {
            if (mounted) widget.onCompleted?.call();
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _cursorTimer?.cancel();
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Branding.splashText;
    final typed = text.substring(0, _visibleCharacters.clamp(0, text.length).toInt());

    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: _background,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                Branding.wordmarkAsset,
                height: 88.0,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 18.0),
              Semantics(
                label: text,
                child: RichText(
                  text: TextSpan(
                    style: const TextStyle(
                      fontFamily: 'LexendDeca',
                      fontSize: 18.0,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                      color: Colors.white,
                    ),
                    children: [
                      TextSpan(text: typed),
                      TextSpan(
                        text: '▌',
                        style: TextStyle(
                          color: _showCursor ? _cursorColor : Colors.transparent,
                        ),
                      ),
                    ],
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
