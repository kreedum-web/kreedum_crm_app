import 'dart:async';

import 'package:flutter/material.dart';

/// Notification banner shown at the top while the app is open.
///  - Goes away by itself after a few seconds.
///  - Swipe it left, right or up to close it at once.
///  - Tap it to open what it's about.
///  - A new notification replaces the old one (they don't queue up).
class InAppBanner {
  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(
    OverlayState overlay, {
    required String title,
    String? body,
    VoidCallback? onTap,
    Duration duration = const Duration(seconds: 4),
  }) {
    hide();
    final key = UniqueKey();
    _entry = OverlayEntry(
      builder: (context) => _Banner(
        key: key,
        title: title,
        body: body,
        onTap: () {
          hide();
          onTap?.call();
        },
        onDismissed: hide,
      ),
    );
    overlay.insert(_entry!);
    _timer = Timer(duration, hide);
  }

  static void hide() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }
}

class _Banner extends StatefulWidget {
  const _Banner({super.key, required this.title, this.body, required this.onTap, required this.onDismissed});
  final String title;
  final String? body;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))..forward();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = MediaQuery.of(context).padding.top + 8;
    return Positioned(
      top: top,
      left: 12,
      right: 12,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -1.2), end: Offset.zero).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOut)),
        child: Dismissible(
          key: const ValueKey('in-app-banner'),
          direction: DismissDirection.horizontal,
          onDismissed: (_) => widget.onDismissed(),
          child: GestureDetector(
            // Swipe up also closes it.
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) < -200) widget.onDismissed();
            },
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              color: theme.colorScheme.inverseSurface,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: widget.onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Row(children: [
                    Icon(Icons.notifications_active, color: theme.colorScheme.inversePrimary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: theme.colorScheme.onInverseSurface, fontWeight: FontWeight.w600)),
                        if ((widget.body ?? '').isNotEmpty)
                          Text(widget.body!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.colorScheme.onInverseSurface)),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: Icon(Icons.close, size: 18, color: theme.colorScheme.onInverseSurface),
                      onPressed: widget.onDismissed,
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
