import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';

/// Shared screen-state components (M0F): loading, empty, error+retry,
/// 404/not-found and 429/rate-limit. They compose the existing tokens,
/// directional layout and theme; all text comes from callers (ARB localized).
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (label != null) ...[
            const SizedBox(height: Spacing.sm),
            Text(label!),
          ],
        ],
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.title, this.message});

  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return _MessageView(
      icon: Icons.inbox_outlined,
      title: title,
      message: message,
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.retryLabel,
    this.onRetry,
  });

  final String message;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return _MessageView(
      icon: Icons.error_outline,
      title: message,
      actionLabel: retryLabel,
      onAction: onRetry,
    );
  }
}

class NotFoundView extends StatelessWidget {
  const NotFoundView({
    super.key,
    required this.title,
    this.message,
    this.backLabel,
    this.onBack,
  });

  final String title;
  final String? message;
  final String? backLabel;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return _MessageView(
      icon: Icons.search_off,
      title: title,
      message: message,
      actionLabel: backLabel,
      onAction: onBack,
    );
  }
}

/// 429 state: shows the server-provided wait and offers a MANUAL retry once
/// the countdown ends. No automatic retry is ever scheduled (authorization).
class RateLimitView extends StatefulWidget {
  const RateLimitView({
    super.key,
    required this.title,
    required this.waitLabel,
    required this.retryLabel,
    this.waitSeconds,
    this.onRetry,
  });

  final String title;

  /// Builds the "wait N seconds" line; receives the remaining seconds.
  final String Function(int seconds) waitLabel;
  final String retryLabel;
  final int? waitSeconds;
  final VoidCallback? onRetry;

  @override
  State<RateLimitView> createState() => RateLimitViewState();
}

class RateLimitViewState extends State<RateLimitView> {
  static const _tick = Duration(seconds: 1);
  int? _remaining;
  bool _timerRunning = false;

  @override
  void initState() {
    super.initState();
    _remaining = widget.waitSeconds;
    _startTimerIfNeeded();
  }

  @override
  void didUpdateWidget(RateLimitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.waitSeconds != widget.waitSeconds) {
      _remaining = widget.waitSeconds;
      _startTimerIfNeeded();
    }
  }

  void _startTimerIfNeeded() {
    if (_timerRunning || _remaining == null) return;
    _timerRunning = true;
    Future.doWhile(() async {
      await Future<void>.delayed(_tick);
      if (!mounted) return false;
      setState(() {
        final current = _remaining;
        _remaining = current == null ? null : (current > 1 ? current - 1 : 0);
      });
      final current = _remaining;
      return current != null && current > 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _remaining;
    final waiting = remaining != null && remaining > 0;
    return _MessageView(
      icon: Icons.hourglass_top,
      title: widget.title,
      message: waiting ? widget.waitLabel(remaining) : null,
      actionLabel: widget.retryLabel,
      onAction: waiting ? null : widget.onRetry,
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: screenPadding(),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48),
            const SizedBox(height: Spacing.md),
            Text(title, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Spacing.sm),
              Text(message!, textAlign: TextAlign.center),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Spacing.md),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
