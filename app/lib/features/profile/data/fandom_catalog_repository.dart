import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../domain/fandom_catalog.dart';
import 'local_fandom_catalog_data.dart';
import 'profile_repository_exception.dart';

/// Acceso al catálogo curado de fandoms y sus atributos.
abstract interface class FandomCatalogRepository {
  Future<List<FandomCatalogItem>> fetchCatalog();
}

/// Catálogo local generado desde `seed.sql` (sin backend / tests).
class LocalFandomCatalogRepository implements FandomCatalogRepository {
  const LocalFandomCatalogRepository();

  @override
  Future<List<FandomCatalogItem>> fetchCatalog() async =>
      LocalFandomCatalogData.catalog;
}

/// Catálogo leído de `public.fandoms` + `public.fandom_attributes`.
class SupabaseFandomCatalogRepository implements FandomCatalogRepository {
  SupabaseFandomCatalogRepository(this._client);

  final SupabaseClient _client;
  List<FandomCatalogItem>? _cache;

  @override
  Future<List<FandomCatalogItem>> fetchCatalog() async {
    final cached = _cache;
    if (cached != null) {
      return cached;
    }
    try {
      final rows = await _client
          .from('fandoms')
          .select('*, fandom_attributes(*)')
          .order('sort_order', ascending: true)
          .order('sort_order', referencedTable: 'fandom_attributes');
      final catalog = FandomCatalogItem.listFromJson(rows);
      if (catalog.isEmpty) {
        throw const ProfileRepositoryException(
          'El catálogo de fandoms está vacío. ¿Has ejecutado seed.sql?',
        );
      }
      return _cache = catalog;
    } on PostgrestException catch (error) {
      throw ProfileRepositoryException(
        'No se pudo cargar el catálogo de fandoms.',
        cause: error,
      );
    }
  }
}

final fandomCatalogRepositoryProvider = Provider<FandomCatalogRepository>((
  ref,
) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return const LocalFandomCatalogRepository();
  }
  return SupabaseFandomCatalogRepository(client);
});

/// Catálogo ordenado listo para la UI.
final fandomCatalogProvider = FutureProvider<List<FandomCatalogItem>>((ref) {
  return ref.watch(fandomCatalogRepositoryProvider).fetchCatalog();
});
