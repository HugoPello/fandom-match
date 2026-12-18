# Plan de Proyecto — Fandom Match (MVP)

**Fandom Match** es una aplicación de citas y amistad estilo Tinder para fans de franquicias y cultura geek, construida con **Flutter** y **Supabase**.

---

## 1. Decisiones cerradas

| Área | Decisión |
| --- | --- |
| **Frontend** | Flutter (Android / iOS / Web) |
| **Estado y DI** | `flutter_riverpod` (Riverpod) |
| **Navegación** | `go_router` |
| **Backend** | Supabase (`supabase_flutter`: PostgreSQL + `JSONB`, Auth, Storage, Realtime, RLS) |
| **Alcance** | MVP pulido y demostrable: perfiles seed/demo para probar swipe, afinidad y matches desde el minuto 1 + flujo real con Auth y chat 1:1 |
| **Ritmo** | Por fases/hitos, sin plazos rígidos |

### Fuera de alcance en v1
- GPS / geolocalización en tiempo real (basta ciudad/región en el perfil).
- Notificaciones push.
- Notas de voz, llamadas o videollamadas.
- Monetización, suscripciones o compras in-app.

---

## 2. Concepto clave y catálogo inicial

### Ficha de personaje
Cada usuario construye un perfil tipo **ficha de personaje**:
- Datos básicos: nombre/alias, edad, ciudad/región, bio corta, foto(s) y modo buscado (**Citas**, **Amistad** o **Ambos**).
- Selección de **1 a 5 fandoms** del catálogo curado inicial.
- Configuración de **1 a 2 atributos propios** por cada fandom elegido, renderizados como *badges* visuales en su tarjeta.

### Catálogo inicial curado (8 sagas)

| Fandom | Atributo 1 | Atributo 2 | Ejemplo de afinidad / choque |
| --- | --- | --- | --- |
| **Harry Potter** | Casa (Gryffindor, Slytherin, Ravenclaw, Hufflepuff) | Rol (Auror, Magizoólogo, Buscador, Pocionero) | *Duelo: Gryffindor vs. Slytherin* |
| **Star Wars** | Facción (Rebelde, Imperio, Jedi, Sith, Mandaloriano) | Color de sable (Azul, Verde, Rojo, Morado, Darksaber) | *Ambos Rebeldes* / *Choque: Jedi vs. Sith* |
| **El Señor de los Anillos (LOTR)** | Raza (Elfo, Enano, Hobbit, Humano, Mago) | Tierra (La Comarca, Rivendel, Gondor, Rohan, Mordor) | *Compañía del Anillo: Elfo + Enano* |
| **Pokémon** | Tipo favorito (Fuego, Agua, Planta, Eléctrico, Fantasma, Dragón) | Generación favorita (Gen I – Gen IX) | *Duelo elemental: Fuego vs. Agua* |
| **Dungeons & Dragons (D&D)** | Clase (Bardo, Mago, Paladín, Pícaro, Bárbaro, Clérigo) | Alineamiento (Legal Bueno, Caótico Neutral, etc.) | *Party equilibrada: Paladín + Pícaro* |
| **Anime** | Género principal (Shonen, Seinen, Shojo, Isekai, Mecha) | Sub o Dub (Subtitulado, Doblado, Ambos) | *Debate eterno: Sub vs. Dub* |
| **Videojuegos** | Plataforma (PC, PlayStation, Xbox, Nintendo, Retro) | Género (RPG, Souls-like, Indie, Co-op, Estrategia) | *Dúo Co-op en PC* |
| **Marvel / DC** | Universo (Marvel, DC, Ambos) | Alineación (Héroe, Antihéroe, Villano) | *Choque: Marvel vs. DC* |

---

## 3. Arquitectura de datos (Supabase / PostgreSQL)

### Tablas principales
1. **`profiles`** — Perfil público del usuario (`id` FK a `auth.users`, `display_name`, `age`, `city`, `bio`, `avatar_url`, `intent_mode` [`dating` | `friendship` | `both`], `is_demo`, `onboarding_completed`, `created_at`, `updated_at`).
2. **`fandoms`** — Catálogo maestro de franquicias (`id`, `slug`, `name`, `icon`, `accent_color`, `sort_order`).
3. **`fandom_attributes`** — Definición de atributos configurables por fandom (`id`, `fandom_id`, `key`, `label`, `options` en `JSONB` con etiquetas, colores/iconos y metadatos de afinidad/rivalidad).
4. **`user_fandoms`** — Fandoms elegidos por cada usuario (`id`, `user_id`, `fandom_id`, `attributes` en `JSONB`, ej. `{"house": "gryffindor", "role": "auror"}`, restricción `UNIQUE(user_id, fandom_id)` y máximo 5 por usuario).
5. **`swipes`** — Interacciones de descubrimiento (`id`, `swiper_id`, `target_id`, `direction` [`like` | `pass` | `super`], `created_at`, `UNIQUE(swiper_id, target_id)`).
6. **`matches`** — Parejas confirmadas (`id`, `user_a`, `user_b`, `created_at`, orden canónico `user_a < user_b` y `UNIQUE(user_a, user_b)`).
7. **`messages`** — Chat 1:1 por match (`id`, `match_id`, `sender_id`, `content`, `created_at`, `read_at`).

### Lógica en base de datos y seguridad
- **Trigger de match automático (`handle_new_swipe`)**: al insertar un `swipe` con `direction IN ('like', 'super')`, comprueba si existe el swipe recíproco del `target_id` hacia `swiper_id` y crea el registro en `matches` automáticamente (idempotente con `ON CONFLICT DO NOTHING`).
- **Auto-match en perfiles demo** (opcional/configurable en Fase 5): facilita que los perfiles marcados como `is_demo = true` generen matches instantáneos para pruebas y demostraciones.
- **Row Level Security (RLS)** en todas las tablas:
  - `fandoms` y `fandom_attributes`: lectura pública para usuarios autenticados.
  - `profiles` y `user_fandoms`: lectura para autenticados; escritura solo del propietario (`auth.uid() = id/user_id`).
  - `swipes`: inserción y lectura propia (`auth.uid() = swiper_id`).
  - `matches`: lectura solo para participantes (`auth.uid() IN (user_a, user_b)`).
  - `messages`: lectura e inserción solo para participantes del `match_id` correspondiente.
- **Storage**: bucket `avatars` con políticas para que cada usuario suba/actualice sus imágenes en su propia carpeta (`<user_id>/...`) y lectura pública para tarjetas.
- **Realtime**: habilitado en `matches` y `messages` para notificaciones de match y chat en directo.

---

## 4. Motor de afinidad, choques y rompehielos

Implementado en Dart puro dentro de `lib/features/discovery/domain/` (fácilmente testeable con tests unitarios):
- **Afinidades (coincidencias):** detecta fandoms compartidos y atributos iguales (ej. *"Ambos Rebeldes"*, *"Misma casa: Ravenclaw"*).
- **Choques / Duelos (rivalidades divertidas):** reglas declarativas por fandom/atributo (ej. *Gryffindor vs. Slytherin*, *Jedi vs. Sith*, *Fuego vs. Agua*, *Marvel vs. DC*, *Sub vs. Dub*).
- **Puntuación de compatibilidad:** porcentaje/nivel orientativo + 1–2 etiquetas destacadas para mostrar sobre la tarjeta y en el modal de *"¡Match!"*.
- **Rompehielos automáticos:** generador de 3 sugerencias de primer mensaje contextualizadas según el fandom compartido o el duelo detectado, tocables para enviar directamente en el chat.

---

## 5. Estructura de carpetas propuesta

Proyecto Flutter en la subcarpeta `app/` junto a `supabase/` en la raíz del repositorio:

```text
fandom-match/
├── AGENTS.md                         # Reglas y flujo de desarrollo agéntico
├── PLAN.md                           # Progreso vivo del proyecto por fases
├── README.md
├── .env.example                      # SUPABASE_URL y SUPABASE_ANON_KEY (sin secretos reales)
├── supabase/
│   ├── config.toml                   # Configuración local opcional de Supabase CLI
│   ├── migrations/
│   │   └── 0001_initial_schema.sql   # Tablas, índices, triggers, RLS y Storage
│   └── seed.sql                      # Catálogo de 8 fandoms + atributos (y perfiles demo en Fase 5)
└── app/                              # Proyecto Flutter (Android / iOS / Web)
    ├── pubspec.yaml
    ├── analysis_options.yaml
    ├── lib/
    │   ├── main.dart                 # Inicialización de Supabase y ProviderScope
    │   ├── app.dart                  # MaterialApp.router + tema geek oscuro/neón
    │   ├── core/
    │   │   ├── config/
    │   │   │   └── env.dart          # Lectura de variables de entorno (--dart-define / .env)
    │   │   ├── router/
    │   │   │   └── app_router.dart   # go_router + guards de auth y onboarding
    │   │   ├── theme/
    │   │   │   ├── app_theme.dart    # Paleta, tipografía y estilos de badges/tarjetas
    │   │   │   └── app_colors.dart
    │   │   ├── supabase/
    │   │   │   └── supabase_provider.dart
    │   │   └── widgets/              # Botones, badges de fandom, estados vacíos, loaders
    │   └── features/
    │       ├── auth/
    │       │   ├── data/             # AuthRepository (email/password + sesión)
    │       │   └── presentation/     # LoginScreen, RegisterScreen, providers
    │       ├── profile/
    │       │   ├── domain/           # Profile, Fandom, FandomAttribute, UserFandom
    │       │   ├── data/             # ProfileRepository, FandomCatalogRepository
    │       │   └── presentation/     # OnboardingWizard, CharacterSheetPreview, EditProfileScreen
    │       ├── discovery/
    │       │   ├── domain/           # AffinityEngine, AffinityBadge, IcebreakerGenerator
    │       │   ├── data/             # DiscoveryRepository (feed filtrado + swipes)
    │       │   └── presentation/     # SwipeDeckScreen, ProfileCard, FilterSheet, MatchModal
    │       └── chat/
    │           ├── domain/           # MatchItem, ChatMessage
    │           ├── data/             # ChatRepository (Realtime stream + envío)
    │           └── presentation/     # MatchesListScreen, ChatScreen, IcebreakerBar
    └── test/
        ├── features/
        │   └── discovery/
        │       └── affinity_engine_test.dart
        └── widget_test.dart
```

---

## 6. Roadmap por fases

### Fase 1 — Base y datos (Completada ✅)
- [x] Revisar repositorio y crear `PLAN.md`.
- [x] Inicializar proyecto Flutter (`android`, `ios`, `web`) con dependencias base (`flutter_riverpod`, `go_router`, `supabase_flutter`).
- [x] Configurar estructura de carpetas por features, tema visual base y esqueleto de `go_router`.
- [x] Crear migración SQL inicial en `supabase/migrations/0001_initial_schema.sql` (`profiles`, `fandoms`, `fandom_attributes`, `user_fandoms`, `swipes`, `matches`, `messages`, trigger de match y políticas RLS).
- [x] Crear `supabase/seed.sql` con el catálogo curado de 8 fandoms y sus atributos/opciones.
- **Criterio de cierre:** proyecto compila sin errores, `dart analyze` limpio y SQL listo para ejecutar en Supabase.

### Fase 2 — Auth y Ficha de Personaje (Completada ✅)
- [x] Flujo de registro e inicio de sesión con Supabase Auth + persistencia de sesión.
- [x] Guardas de navegación en `go_router` (no autenticado → Auth; sin ficha → Onboarding; completo → Home).
- [x] Onboarding paso a paso: datos básicos + modo (*Citas / Amistad / Ambos*) + selección de 1–5 fandoms + configuración de 1–2 atributos por fandom + subida de avatar a Supabase Storage.
- [x] Vista previa en vivo de la **ficha de personaje** con *badges* visuales.
- [x] Pantalla de visualización y edición del propio perfil.
- **Criterio de cierre:** un usuario nuevo puede registrarse, crear su ficha de personaje y verla persistida en Supabase.

### Fase 3 — Swipe, Filtros y Afinidad (Completada ✅)
- [x] Feed de perfiles candidatos excluyendo ya swipeados y el propio perfil.
- [x] Filtros por fandom(s) y modo (*Citas / Amistad / Ambos*).
- [x] Motor de afinidad y choques (`AffinityEngine`) con tests unitarios.
- [x] Stack de tarjetas deslizables (gestos + botones Like / Pass / Super) con etiquetas de afinidad/duelo y detalle expandible de la ficha.
- [x] Pantalla/modal de *"¡Match!"* al producirse coincidencia mutua, con acceso directo al chat.
- **Criterio de cierre:** flujo completo de filtrado, swipe, cálculo de afinidad/choques y creación real de matches.

### Fase 4 — Chat Realtime y Rompehielos (Completada ✅)
- [x] Pantalla de lista de matches con último mensaje, ordenados por actividad reciente.
- [x] Chat 1:1 en tiempo real usando Supabase Realtime (`messages`).
- [x] Barra de **rompehielos automáticos** contextualizados según fandoms compartidos/opuestos cuando el chat está recién iniciado.
- **Criterio de cierre:** dos usuarios con match pueden chatear en tiempo real y enviar sugerencias de rompehielos.

### Fase 5 — Perfiles Demo, Pulido y Despliegue
- [ ] Seed de 12–15 perfiles ficticios realistas y variados (con avatares, bios y combinaciones de fandoms) para probar la app desde el minuto 1.
- [ ] Pulido visual: microanimaciones en swipe y match, estados vacíos, manejo de errores y responsive básico para Web.
- [ ] Build Web para demo en vivo + build APK Android.
- **Criterio de cierre:** demo funcional de extremo a extremo lista para compartir y probar.
