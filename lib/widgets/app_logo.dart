import 'package:flutter/material.dart';

/// The Kreedum logo from assets/branding/logo.png.
/// If the file is missing it shows a plain icon instead of crashing.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.18),
      child: Image.asset(
        'assets/branding/logo.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(Icons.storefront_rounded, size: size * 0.8, color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}
