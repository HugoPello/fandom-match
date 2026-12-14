import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/avatar_upload_policy.dart';
import '../domain/character_sheet_draft.dart';
import '../domain/fandom_catalog.dart';
import '../domain/fandom_summary.dart';
import '../domain/intent_mode.dart';
import '../domain/selected_fandom_config.dart';
import 'fandom_catalog_repository.dart';
import 'local_fandom_catalog_data.dart';
import 'profile_repository_exception.dart';

export 'profile_repository_exception.dart';

/// Ficha persistida: resumen visual + borrador editable con valores crudos.
@immutable
class CurrentCharacterSheet {
  const CurrentCharacterSheet({required this.profile, required this.draft});

  final CharacterProfileSummary profile;
  final CharacterSheetDraft draft;
}

/// Contrato para leer y actualizar la ficha de personaje del usuario.
abstract interface class ProfileRepository {
  /// Ficha de ejemplo síncrona (compatibilidad con Fase 1).
  CharacterProfileSummary getSampleProfile();

  /// Ficha del usuario actual, o `null` si aún no existe.
  Future<CurrentCharacterSheet?> fetchCurrentSheet();

  /// Resumen visual de la ficha del usuario actual, o `null`.
  Future<CharacterProfileSummary?> fetchCurrentProfile();

  /// Sube el avatar y devuelve su URL (pública o data URI en local).
  Future<String> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    required String mimeType,
  });

  /// Valida y persiste la ficha completa; devuelve el resumen resultante.
  Future<CharacterProfileSummary> saveCharacterSheet(CharacterSheetDraft draft);
}

/// Ficha de ejemplo construida sobre el catálogo real (valores del seed).
const CharacterSheetDraft kSampleCharacterSheetDraft = CharacterSheetDraft(
  displayName: 'Alex Nova',
  age: 27,
  city: 'Madrid',
  bio:
      'Buscando dúo para maratón de la trilogía original, partidas de '
      'D&D los domingos y debates eternos sobre casas de Hogwarts.',
  intentMode: IntentMode.both,
  selectedFandoms: [
    SelectedFandomConfig(
      fandomId: 'harry-potter',
      selectedAttributes: {'house': 'gryffindor', 'role': 'auror'},
    ),
    SelectedFandomConfig(
      fandomId: 'star-wars',
      selectedAttributes: {'faction': 'rebel', 'lightsaber_color': 'blue'},
      sortOrder: 1,
    ),
    SelectedFandomConfig(
      fandomId: 'dnd',
      selectedAttributes: {'class': 'bard', 'alignment': 'chaotic_good'},
      sortOrder: 2,
    ),
  ],
);

/// Valida un avatar y lanza [ProfileRepositoryException] si no es aceptable.
void _ensureValidAvatar(Uint8List bytes, String extension, String mimeType) {
  final error = AvatarUploadPolicy.validate(
    sizeBytes: bytes.length,
    mimeType: mimeType,
    fileExtension: extension,
    bytes: bytes,
  );
  if (error != null) {
    throw ProfileRepositoryException(error);
  }
}

/// Implementación en memoria para modo local (sin `--dart-define`) y tests,
/// con aislamiento por `userId` para no filtrar fichas entre cuentas locales.
class LocalProfileRepository implements ProfileRepository {
  LocalProfileRepository({
    List<FandomCatalogItem>? catalog,
    CharacterSheetDraft? initialDraft = kSampleCharacterSheetDraft,
    this.userIdResolver,
  }) : _catalog = catalog ?? LocalFandomCatalogData.catalog {
    if (initialDraft != null) {
      _draftsByUserId[localUserId] = initialDraft;
      _draftsByUserId[LocalMemoryAuthRepository.demoUserId] = initialDraft;
    }
  }

  static const String localUserId = 'local-player-1';

  final List<FandomCatalogItem> _catalog;
  final String? Function()? userIdResolver;
  final Map<String, CharacterSheetDraft> _draftsByUserId =
      <String, CharacterSheetDraft>{};

  String _activeUserId() => userIdResolver?.call() ?? localUserId;

  /// Último borrador persistido para el usuario activo (útil en tests).
  CharacterSheetDraft? get savedDraft => _draftsByUserId[_activeUserId()];

  @override
  CharacterProfileSummary getSampleProfile() {
    return kSampleCharacterSheetDraft.toSummary(
      id: localUserId,
      catalog: _catalog,
    );
  }

  @override
  Future<CurrentCharacterSheet?> fetchCurrentSheet() async {
    final uid = userIdResolver != null ? userIdResolver!() : localUserId;
    if (uid == null) {
      return null;
    }
    final draft = _draftsByUserId[uid];
    if (draft == null) {
      return null;
    }
    return CurrentCharacterSheet(
      profile: draft.toSummary(id: uid, catalog: _catalog),
      draft: draft,
    );
  }

  @override
  Future<CharacterProfileSummary?> fetchCurrentProfile() async =>
      (await fetchCurrentSheet())?.profile;

  @override
  Future<String> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    required String mimeType,
  }) async {
    final normalizedMime = AvatarUploadPolicy.normalizeMimeType(mimeType);
    final normalizedExt = AvatarUploadPolicy.normalizeExtension(fileExtension);
    _ensureValidAvatar(bytes, normalizedExt, normalizedMime);
    return UriData.fromBytes(bytes, mimeType: normalizedMime).toString();
  }

  @override
  Future<CharacterProfileSummary> saveCharacterSheet(
    CharacterSheetDraft draft,
  ) async {
    draft.ensureValid(_catalog);
    final uid = _activeUserId();
    final normalized = draft.copyWith(
      displayName: draft.displayName.trim(),
      city: draft.city.trim(),
      bio: draft.bio.trim(),
      selectedFandoms: draft.orderedFandoms,
    );
    _draftsByUserId[uid] = normalized;
    return normalized.toSummary(id: uid, catalog: _catalog);
  }
}

/// Implementación real sobre Supabase (PostgREST + Storage) respetando RLS.
class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client, this._catalogRepository);

  static const String avatarsBucket = 'avatars';

  final SupabaseClient _client;
  final FandomCatalogRepository _catalogRepository;

  String _requireUserId() {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const ProfileRepositoryException(
        'Tu sesión ha caducado. Inicia sesión de nuevo.',
      );
    }
    return user.id;
  }

  @override
  CharacterProfileSummary getSampleProfile() {
    return kSampleCharacterSheetDraft.toSummary(
      id: LocalProfileRepository.localUserId,
      catalog: LocalFandomCatalogData.catalog,
    );
  }

  @override
  Future<CurrentCharacterSheet?> fetchCurrentSheet() async {
    final uid = _requireUserId();
    try {
      final profileRow = await _client
          .from('profiles')
          .select()
          .eq('id', uid)
          .maybeSingle();
      if (profileRow == null) {
        return null;
      }
      final fandomRows = await _client
          .from('user_fandoms')
          .select('fandom_id, attributes, sort_order')
          .eq('user_id', uid)
          .order('sort_order', ascending: true);
      final catalog = await _catalogRepository.fetchCatalog();

      final ageRaw = profileRow['age'];
      final draft = CharacterSheetDraft(
        displayName: (profileRow['display_name'] ?? '').toString(),
        age: ageRaw is num ? ageRaw.toInt() : null,
        city: (profileRow['city'] ?? '').toString(),
        bio: (profileRow['bio'] ?? '').toString(),
        intentMode: IntentMode.fromValue(
          (profileRow['intent_mode'] ?? 'both').toString(),
        ),
        avatarUrl: profileRow['avatar_url'] as String?,
        selectedFandoms: [
          for (final row in fandomRows) SelectedFandomConfig.fromJson(row),
        ],
      );
      final profile = draft
          .toSummary(
            id: uid,
            catalog: catalog,
            onboardingCompleted: profileRow['onboarding_completed'] == true,
          )
          .copyWith(isDemo: profileRow['is_demo'] == true);
      return CurrentCharacterSheet(profile: profile, draft: draft);
    } on PostgrestException catch (error) {
      throw ProfileRepositoryException(
        'No se pudo cargar tu ficha de personaje.',
        cause: error,
      );
    }
  }

  @override
  Future<CharacterProfileSummary?> fetchCurrentProfile() async =>
      (await fetchCurrentSheet())?.profile;

  @override
  Future<String> uploadAvatar({
    required Uint8List bytes,
    required String fileExtension,
    required String mimeType,
  }) async {
    final extension = AvatarUploadPolicy.normalizeExtension(fileExtension);
    final normalizedMime = AvatarUploadPolicy.normalizeMimeType(mimeType);
    _ensureValidAvatar(bytes, extension, normalizedMime);
    final uid = _requireUserId();
    // La primera carpeta DEBE ser el uid (policy avatars_*_own_folder).
    final path =
        '$uid/avatar_${DateTime.now().millisecondsSinceEpoch}.$extension';
    try {
      final storage = _client.storage.from(avatarsBucket);
      await storage.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(upsert: true, contentType: normalizedMime),
      );
      return storage.getPublicUrl(path);
    } on StorageException catch (error) {
      throw ProfileRepositoryException(
        'No se pudo subir tu avatar. Inténtalo de nuevo.',
        cause: error,
      );
    }
  }

  @override
  Future<CharacterProfileSummary> saveCharacterSheet(
    CharacterSheetDraft draft,
  ) async {
    final catalog = await _catalogRepository.fetchCatalog();
    draft.ensureValid(catalog);
    final uid = _requireUserId();
    final ordered = draft.orderedFandoms;
    final normalized = draft.copyWith(selectedFandoms: ordered);

    try {
      // 1. Asegurar/actualizar fila de perfil sin activar onboarding_completed
      //    todavía, de modo que si falla la sincronización de user_fandoms no
      //    quede marcado como completado sin fandoms.
      await _client
          .from('profiles')
          .upsert(
            normalized.toProfileRow(uid, onboardingCompleted: null),
            onConflict: 'id',
          );

      // 2. Borrar primero los fandoms retirados para no superar el tope de 5
      //    del trigger enforce_max_user_fandoms() durante la edición.
      final existingRows = await _client
          .from('user_fandoms')
          .select('fandom_id')
          .eq('user_id', uid);
      final toRemove = fandomIdsToRemove(
        existing: existingRows.map((row) => row['fandom_id'].toString()),
        next: ordered.map((selection) => selection.fandomId),
      );
      if (toRemove.isNotEmpty) {
        await _client
            .from('user_fandoms')
            .delete()
            .eq('user_id', uid)
            .inFilter('fandom_id', toRemove);
      }

      // 3. Upsert de la selección actual de fandoms.
      await _client.from('user_fandoms').upsert([
        for (final selection in ordered) selection.toUserFandomRow(uid),
      ], onConflict: 'user_id,fandom_id');

      // 4. Confirmar onboarding_completed = true solo cuando perfil y fandoms
      //    están íntegramente sincronizados (is_demo = false por policy RLS).
      await _client
          .from('profiles')
          .update({'onboarding_completed': true, 'is_demo': false})
          .eq('id', uid);
    } on PostgrestException catch (error) {
      throw ProfileRepositoryException(
        'No se pudo guardar tu ficha de personaje.',
        cause: error,
      );
    }

    return normalized.toSummary(id: uid, catalog: catalog);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return LocalProfileRepository(
      userIdResolver: () => ref.read(currentAuthUserProvider)?.id,
    );
  }
  return SupabaseProfileRepository(
    client,
    ref.watch(fandomCatalogRepositoryProvider),
  );
});

/// Ficha de ejemplo síncrona (compatibilidad con Fase 1).
final currentCharacterProfileProvider = Provider<CharacterProfileSummary>((
  ref,
) {
  return ref.watch(profileRepositoryProvider).getSampleProfile();
});

/// Ficha persistida del usuario autenticado actual (aislada por `userId`).
final currentCharacterSheetProvider = FutureProvider<CurrentCharacterSheet?>((
  ref,
) async {
  final userId = ref.watch(
    currentAuthUserProvider.select((user) => user?.id),
  );
  if (userId == null) {
    return null;
  }
  return ref.watch(profileRepositoryProvider).fetchCurrentSheet();
}, retry: (retryCount, error) => null);

/// Resumen visual reactivo de la ficha del usuario actual.
final currentProfileProvider = FutureProvider<CharacterProfileSummary?>((
  ref,
) async {
  final sheet = await ref.watch(currentCharacterSheetProvider.future);
  return sheet?.profile;
}, retry: (retryCount, error) => null);
