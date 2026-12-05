/// Barrel for the catalog feature (boundary rule: other features may import
/// a feature only through its barrel).
library;

export 'package:multistore_app/features/catalog/domain/catalog_models.dart';
export 'package:multistore_app/features/catalog/presentation/catalog_error_view.dart';
export 'package:multistore_app/features/catalog/presentation/catalog_providers.dart'
    show PagedState, catalogRepositoryProvider;
export 'package:multistore_app/features/catalog/presentation/widgets/paged_list_view.dart';
export 'package:multistore_app/features/catalog/presentation/widgets/price_text.dart';
