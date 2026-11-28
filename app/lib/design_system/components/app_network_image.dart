import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';

/// Product image via `Image.network` (D3, decision: cached_network_image
/// deferred). Provides loading, error and empty-image placeholders and never
/// blocks product details from rendering.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    required this.errorLabel,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  /// Resolved absolute D3 URL; null renders the empty-image placeholder.
  final String? url;
  final String errorLabel;
  final BoxFit fit;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    if (url == null) {
      return _Placeholder(
        icon: Icons.image_outlined,
        label: null,
        width: width,
        height: height,
      );
    }
    return Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return SizedBox(
          width: width,
          height: height,
          child: const Center(child: CircularProgressIndicator()),
        );
      },
      errorBuilder: (context, error, stackTrace) => _Placeholder(
        icon: Icons.broken_image_outlined,
        label: errorLabel,
        width: width,
        height: height,
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.icon,
    required this.label,
    this.width,
    this.height,
  });

  final IconData icon;
  final String? label;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32),
            if (label != null) ...[
              const SizedBox(height: Spacing.xs),
              Text(label!, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}
