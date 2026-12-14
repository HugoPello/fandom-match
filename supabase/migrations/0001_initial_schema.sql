-- =============================================================================
-- Fandom Match — 0001_initial_schema.sql
--
-- Esquema inicial del MVP:
--   * 7 tablas: profiles, fandoms, fandom_attributes, user_fandoms, swipes,
--     matches, messages.
--   * Triggers: updated_at, alta automática de perfil, límite de 5 fandoms,
--     inmutabilidad de swipes y creación automática de matches.
--   * RPC segura mark_messages_read() para marcar mensajes como leídos.
--   * Row Level Security en TODAS las tablas.
--   * Bucket de Storage `avatars` + políticas.
--   * Publicación Realtime para matches y messages.
--
-- La migración es transaccional (BEGIN/COMMIT) e idempotente: puede
-- re-ejecutarse sin error (IF NOT EXISTS, CREATE OR REPLACE, DROP ... IF EXISTS).
--
-- Convención de seguridad: toda función SECURITY DEFINER fija
-- `search_path = public, pg_temp` (pg_temp al final para evitar que objetos
-- temporales suplanten tablas) y referencia los objetos con esquema explícito.
-- En las políticas se usa `(select auth.uid())` para que Postgres evalúe
-- auth.uid() una sola vez por consulta (initPlan) en lugar de una vez por fila.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 0. Extensiones
-- -----------------------------------------------------------------------------
-- gen_random_uuid() es nativa desde PG13, pero se declara pgcrypto por
-- compatibilidad. En Supabase las extensiones viven en el esquema `extensions`.
create extension if not exists pgcrypto with schema extensions;

-- -----------------------------------------------------------------------------
-- 1. Utilidades genéricas
-- -----------------------------------------------------------------------------

-- Mantiene updated_at al día en cada UPDATE.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- =============================================================================
-- 2. Tablas
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 2.1 profiles — perfil público (1:1 con auth.users)
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id                   uuid primary key references auth.users (id) on delete cascade,
  display_name         text not null default '',
  age                  integer check (age is null or (age >= 18 and age <= 120)),
  city                 text not null default '',
  bio                  text not null default '' check (char_length(bio) <= 500),
  avatar_url           text,
  intent_mode          text not null default 'both'
                         check (intent_mode in ('dating', 'friendship', 'both')),
  is_demo              boolean not null default false,
  onboarding_completed boolean not null default false,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);

comment on table public.profiles is
  'Ficha pública del usuario. id = auth.users.id. Los perfiles demo (is_demo) solo se crean desde seed/servicio.';
comment on column public.profiles.is_demo is
  'Perfil ficticio para demos: hace match instantáneo al recibir like/super. Un usuario no puede marcarse a sí mismo como demo (RLS).';

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 2.2 fandoms — catálogo maestro de franquicias
-- -----------------------------------------------------------------------------
create table if not exists public.fandoms (
  id           uuid primary key default gen_random_uuid(),
  slug         text not null unique,
  name         text not null,
  icon         text not null,
  accent_color text not null,
  description  text not null default '',
  sort_order   integer not null default 0,
  created_at   timestamptz not null default now()
);

comment on table public.fandoms is 'Catálogo curado de fandoms (solo escritura vía migraciones/seed).';

-- -----------------------------------------------------------------------------
-- 2.3 fandom_attributes — atributos configurables por fandom
-- -----------------------------------------------------------------------------
create table if not exists public.fandom_attributes (
  id          uuid primary key default gen_random_uuid(),
  fandom_id   uuid not null references public.fandoms (id) on delete cascade,
  key         text not null,
  label       text not null,
  sort_order  integer not null default 0,
  -- [{ "value", "label", "emoji", "color" }, ...]
  options     jsonb not null default '[]'::jsonb check (jsonb_typeof(options) = 'array'),
  -- [{ "type": "affinity"|"clash", "values": [a, b], "badge_label", "icebreaker" }, ...]
  match_rules jsonb not null default '[]'::jsonb check (jsonb_typeof(match_rules) = 'array'),
  created_at  timestamptz not null default now(),
  unique (fandom_id, key)
);

comment on column public.fandom_attributes.options is
  'Array JSON de opciones: {value, label, emoji, color}.';
comment on column public.fandom_attributes.match_rules is
  'Array JSON de reglas declarativas de afinidad/choque: {type, values[2], badge_label, icebreaker}.';

-- -----------------------------------------------------------------------------
-- 2.4 user_fandoms — fandoms elegidos por cada usuario (máx. 5)
-- -----------------------------------------------------------------------------
create table if not exists public.user_fandoms (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles (id) on delete cascade,
  fandom_id  uuid not null references public.fandoms (id) on delete cascade,
  -- Ej.: {"house": "gryffindor", "role": "auror"}
  attributes jsonb not null default '{}'::jsonb check (jsonb_typeof(attributes) = 'object'),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, fandom_id)
);

drop trigger if exists user_fandoms_set_updated_at on public.user_fandoms;
create trigger user_fandoms_set_updated_at
  before update on public.user_fandoms
  for each row execute function public.set_updated_at();

-- Límite de 5 fandoms por usuario.
-- Se bloquea la fila del perfil (FOR UPDATE) para serializar inserciones
-- concurrentes del mismo usuario y evitar superar el límite por carrera.
-- SECURITY DEFINER: el bloqueo y el recuento no deben depender de RLS.
create or replace function public.enforce_max_user_fandoms()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer;
begin
  -- En UPDATE solo importa si cambia user_id o fandom_id.
  if tg_op = 'UPDATE'
     and new.user_id is not distinct from old.user_id
     and new.fandom_id is not distinct from old.fandom_id then
    return new;
  end if;

  perform 1 from public.profiles where id = new.user_id for update;

  -- Se excluye new.fandom_id para que un UPSERT (ON CONFLICT (user_id, fandom_id) DO UPDATE)
  -- sobre uno de los 5 fandoms ya existentes del usuario no falle en BEFORE INSERT.
  select count(*) into v_count
  from public.user_fandoms
  where user_id = new.user_id
    and fandom_id <> new.fandom_id
    and (tg_op <> 'UPDATE' or id <> old.id);

  if v_count >= 5 then
    raise exception 'Un usuario no puede tener más de 5 fandoms'
      using errcode = 'check_violation',
            hint = 'Elimina un fandom antes de añadir otro.';
  end if;

  return new;
end;
$$;

drop trigger if exists user_fandoms_enforce_max on public.user_fandoms;
create trigger user_fandoms_enforce_max
  before insert or update of user_id, fandom_id on public.user_fandoms
  for each row execute function public.enforce_max_user_fandoms();

-- -----------------------------------------------------------------------------
-- 2.5 swipes — interacciones de descubrimiento
-- -----------------------------------------------------------------------------
create table if not exists public.swipes (
  id         uuid primary key default gen_random_uuid(),
  swiper_id  uuid not null references public.profiles (id) on delete cascade,
  target_id  uuid not null references public.profiles (id) on delete cascade,
  direction  text not null check (direction in ('like', 'pass', 'super')),
  created_at timestamptz not null default now(),
  unique (swiper_id, target_id),
  check (swiper_id <> target_id)
);

-- Un swipe solo puede cambiar de `direction`: swiper_id / target_id son
-- inmutables (compatible con upsert, que reescribe los mismos valores).
create or replace function public.guard_swipe_immutable_columns()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.swiper_id is distinct from old.swiper_id
     or new.target_id is distinct from old.target_id then
    raise exception 'swiper_id y target_id no se pueden modificar en un swipe'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists swipes_guard_immutable on public.swipes;
create trigger swipes_guard_immutable
  before update on public.swipes
  for each row execute function public.guard_swipe_immutable_columns();

-- -----------------------------------------------------------------------------
-- 2.6 matches — parejas confirmadas (orden canónico user_a < user_b)
-- -----------------------------------------------------------------------------
create table if not exists public.matches (
  id         uuid primary key default gen_random_uuid(),
  user_a     uuid not null references public.profiles (id) on delete cascade,
  user_b     uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  check (user_a < user_b),
  unique (user_a, user_b)
);

-- Incluye user_a y user_b en eventos DELETE de Realtime al hacer unmatch.
alter table public.matches replica identity full;

-- -----------------------------------------------------------------------------
-- 2.7 messages — chat 1:1 por match
-- -----------------------------------------------------------------------------
create table if not exists public.messages (
  id         uuid primary key default gen_random_uuid(),
  match_id   uuid not null references public.matches (id) on delete cascade,
  sender_id  uuid not null references public.profiles (id) on delete cascade,
  content    text not null
               check (char_length(btrim(content)) > 0 and char_length(content) <= 2000),
  created_at timestamptz not null default now(),
  read_at    timestamptz
);

-- =============================================================================
-- 3. Lógica de negocio en base de datos
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 3.1 Alta automática de perfil al registrarse en Auth
-- -----------------------------------------------------------------------------
-- Crea la fila inicial en public.profiles para cada nuevo auth.users.
-- display_name se toma de raw_user_meta_data.display_name si viene en el signUp
-- (supabase.auth.signUp(data: {'display_name': ...})).
--
-- Compatibilidad con perfiles demo (Fase 5): el seed insertará primero en
-- auth.users (este trigger crea el perfil vacío) y después hará
--   insert into public.profiles (...) values (...)
--   on conflict (id) do update set display_name = excluded.display_name, ...,
--                                   is_demo = true, onboarding_completed = true;
-- El seed se ejecuta como `postgres` (sin RLS), por lo que puede fijar is_demo.
-- ON CONFLICT DO NOTHING aquí garantiza que el orden de inserción no rompa nada.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'display_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_auth_user();

-- -----------------------------------------------------------------------------
-- 3.2 Match automático al hacer like/super
-- -----------------------------------------------------------------------------
-- Se crea un match cuando un like/super:
--   a) es recíproco (el destino ya dio like/super al autor), o
--   b) va dirigido a un perfil demo (is_demo = true) → match instantáneo.
-- SECURITY DEFINER porque el autor no puede leer los swipes ajenos (RLS) ni
-- insertar en matches directamente.
-- Cambiar un like a pass NO deshace el match (para eso existe DELETE/unmatch).
create or replace function public.handle_new_swipe()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.direction not in ('like', 'super') then
    return new;
  end if;

  if exists (
       select 1
       from public.swipes s
       where s.swiper_id = new.target_id
         and s.target_id = new.swiper_id
         and s.direction in ('like', 'super')
     )
     or exists (
       select 1
       from public.profiles p
       where p.id = new.target_id
         and p.is_demo
     )
  then
    insert into public.matches (user_a, user_b)
    values (least(new.swiper_id, new.target_id), greatest(new.swiper_id, new.target_id))
    on conflict (user_a, user_b) do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists on_swipe_check_match on public.swipes;
create trigger on_swipe_check_match
  after insert on public.swipes
  for each row execute function public.handle_new_swipe();

-- Al hacer unmatch (DELETE en public.matches), convierte ambos swipes previos a
-- 'pass' para impedir cualquier recreación unilateral del match sin nuevo
-- consentimiento mutuo.
create or replace function public.handle_match_deleted()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.swipes
     set direction = 'pass'
   where (swiper_id = old.user_a and target_id = old.user_b)
      or (swiper_id = old.user_b and target_id = old.user_a);
  return old;
end;
$$;

drop trigger if exists on_match_deleted_reset_swipes on public.matches;
create trigger on_match_deleted_reset_swipes
  after delete on public.matches
  for each row execute function public.handle_match_deleted();

-- -----------------------------------------------------------------------------
-- 3.3 RPC: marcar mensajes como leídos
-- -----------------------------------------------------------------------------
-- RLS no filtra por columnas: una política UPDATE en messages permitiría al
-- receptor reescribir content/sender_id. Por eso NO hay UPDATE directo y el
-- único camino es esta función, que solo toca read_at de los mensajes
-- recibidos (no enviados) por el usuario actual en ese match.
-- Uso desde Flutter: supabase.rpc('mark_messages_read', params: {'p_match_id': id})
create or replace function public.mark_messages_read(p_match_id uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid     uuid := auth.uid();
  v_updated integer;
begin
  if v_uid is null then
    raise exception 'No autenticado' using errcode = '28000';
  end if;

  if not exists (
    select 1
    from public.matches m
    where m.id = p_match_id
      and v_uid in (m.user_a, m.user_b)
  ) then
    raise exception 'Match no encontrado o sin acceso' using errcode = '42501';
  end if;

  update public.messages
     set read_at = now()
   where match_id = p_match_id
     and sender_id <> v_uid
     and read_at is null;

  get diagnostics v_updated = row_count;
  return v_updated;
end;
$$;

-- =============================================================================
-- 4. Índices
-- =============================================================================
-- Cubiertos implícitamente por UNIQUE (no se duplican):
--   fandoms(slug)
--   fandom_attributes(fandom_id, key)   → búsquedas por fandom_id
--   user_fandoms(user_id, fandom_id)    → búsquedas por user_id
--   swipes(swiper_id, target_id)        → "a quién he swipeado" / exclusión del feed
--   matches(user_a, user_b)             → búsquedas por user_a

-- Feed de descubrimiento: perfiles con ficha completa filtrados por modo.
create index if not exists profiles_discovery_idx
  on public.profiles (onboarding_completed, intent_mode);

create index if not exists fandoms_sort_order_idx
  on public.fandoms (sort_order);

-- Filtro "perfiles que comparten fandom X".
create index if not exists user_fandoms_fandom_id_idx
  on public.user_fandoms (fandom_id);

-- Swipe recíproco (trigger de match) y FK target_id.
create index if not exists swipes_target_swiper_idx
  on public.swipes (target_id, swiper_id);

-- Matches donde el usuario es user_b (user_a ya lo cubre el UNIQUE).
create index if not exists matches_user_b_idx
  on public.matches (user_b);

-- Historial de chat paginado y último mensaje por match.
create index if not exists messages_match_created_idx
  on public.messages (match_id, created_at desc);

-- FK sender_id (borrado en cascada de perfiles).
create index if not exists messages_sender_id_idx
  on public.messages (sender_id);

-- Contador de no leídos por match.
create index if not exists messages_unread_idx
  on public.messages (match_id)
  where read_at is null;

-- =============================================================================
-- 5. Row Level Security
-- =============================================================================
alter table public.profiles          enable row level security;
alter table public.fandoms           enable row level security;
alter table public.fandom_attributes enable row level security;
alter table public.user_fandoms      enable row level security;
alter table public.swipes            enable row level security;
alter table public.matches           enable row level security;
alter table public.messages          enable row level security;

-- -----------------------------------------------------------------------------
-- 5.1 fandoms / fandom_attributes — catálogo de solo lectura
-- -----------------------------------------------------------------------------
-- Lectura también para `anon` para poder previsualizar el catálogo antes del
-- registro. Sin políticas de escritura: solo migraciones/seed (postgres).
drop policy if exists "fandoms_select_all" on public.fandoms;
create policy "fandoms_select_all"
  on public.fandoms for select
  to anon, authenticated
  using (true);

drop policy if exists "fandom_attributes_select_all" on public.fandom_attributes;
create policy "fandom_attributes_select_all"
  on public.fandom_attributes for select
  to anon, authenticated
  using (true);

-- -----------------------------------------------------------------------------
-- 5.2 profiles
-- -----------------------------------------------------------------------------
drop policy if exists "profiles_select_authenticated" on public.profiles;
create policy "profiles_select_authenticated"
  on public.profiles for select
  to authenticated
  using (true);

-- Un usuario solo crea/edita su propio perfil y nunca puede marcarse como demo.
drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
  on public.profiles for insert
  to authenticated
  with check (id = (select auth.uid()) and is_demo = false);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()) and is_demo = false);

-- Sin DELETE: el perfil se elimina en cascada al borrar la cuenta de auth.users.

-- -----------------------------------------------------------------------------
-- 5.3 user_fandoms
-- -----------------------------------------------------------------------------
drop policy if exists "user_fandoms_select_authenticated" on public.user_fandoms;
create policy "user_fandoms_select_authenticated"
  on public.user_fandoms for select
  to authenticated
  using (true);

drop policy if exists "user_fandoms_insert_own" on public.user_fandoms;
create policy "user_fandoms_insert_own"
  on public.user_fandoms for insert
  to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists "user_fandoms_update_own" on public.user_fandoms;
create policy "user_fandoms_update_own"
  on public.user_fandoms for update
  to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists "user_fandoms_delete_own" on public.user_fandoms;
create policy "user_fandoms_delete_own"
  on public.user_fandoms for delete
  to authenticated
  using (user_id = (select auth.uid()));

-- -----------------------------------------------------------------------------
-- 5.4 swipes — privados del autor
-- -----------------------------------------------------------------------------
-- Solo el autor ve sus swipes: nadie puede saber quién le dio like antes del
-- match (el trigger SECURITY DEFINER es el único que cruza ambos lados).
drop policy if exists "swipes_select_own" on public.swipes;
create policy "swipes_select_own"
  on public.swipes for select
  to authenticated
  using (swiper_id = (select auth.uid()));

drop policy if exists "swipes_insert_own" on public.swipes;
create policy "swipes_insert_own"
  on public.swipes for insert
  to authenticated
  with check (swiper_id = (select auth.uid()));

-- Sin UPDATE ni DELETE desde cliente: en v1 los swipes son definitivos, lo que
-- además evita recrear unilateralmente un match tras un unmatch.
drop policy if exists "swipes_update_own" on public.swipes;

-- -----------------------------------------------------------------------------
-- 5.5 matches — solo participantes
-- -----------------------------------------------------------------------------
-- Sin INSERT/UPDATE desde cliente: solo el trigger handle_new_swipe crea matches.
drop policy if exists "matches_select_participant" on public.matches;
create policy "matches_select_participant"
  on public.matches for select
  to authenticated
  using ((select auth.uid()) in (user_a, user_b));

-- Unmatch: cualquiera de los dos puede deshacer el match (borra el chat en cascada).
drop policy if exists "matches_delete_participant" on public.matches;
create policy "matches_delete_participant"
  on public.matches for delete
  to authenticated
  using ((select auth.uid()) in (user_a, user_b));

-- -----------------------------------------------------------------------------
-- 5.6 messages — solo participantes del match
-- -----------------------------------------------------------------------------
drop policy if exists "messages_select_participant" on public.messages;
create policy "messages_select_participant"
  on public.messages for select
  to authenticated
  using (
    exists (
      select 1
      from public.matches m
      where m.id = messages.match_id
        and (select auth.uid()) in (m.user_a, m.user_b)
    )
  );

drop policy if exists "messages_insert_participant" on public.messages;
create policy "messages_insert_participant"
  on public.messages for insert
  to authenticated
  with check (
    sender_id = (select auth.uid())
    and read_at is null
    and exists (
      select 1
      from public.matches m
      where m.id = messages.match_id
        and (select auth.uid()) in (m.user_a, m.user_b)
    )
  );

-- Sin UPDATE ni DELETE directos: read_at se marca vía mark_messages_read().

-- -----------------------------------------------------------------------------
-- 5.7 Privilegios de funciones
-- -----------------------------------------------------------------------------
-- Las funciones de trigger no deben poder invocarse como RPC.
revoke all on function public.handle_new_auth_user()          from public, anon, authenticated;
revoke all on function public.handle_new_swipe()              from public, anon, authenticated;
revoke all on function public.handle_match_deleted()          from public, anon, authenticated;
revoke all on function public.enforce_max_user_fandoms()      from public, anon, authenticated;
revoke all on function public.guard_swipe_immutable_columns() from public, anon, authenticated;
revoke all on function public.set_updated_at()                from public, anon, authenticated;

revoke all on function public.mark_messages_read(uuid) from public, anon;
grant execute on function public.mark_messages_read(uuid) to authenticated;

-- =============================================================================
-- 6. Storage — bucket `avatars`
-- =============================================================================
-- Bucket público (las tarjetas muestran el avatar vía URL pública), 5 MiB,
-- solo imágenes. Ruta obligatoria: avatars/<auth.uid()>/<fichero>.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars',
  'avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public             = excluded.public,
      file_size_limit    = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Las URLs públicas (/storage/v1/object/public/avatars/...) se sirven gracias a
-- `public = true` en el bucket sin requerir SELECT abierto en storage.objects.
-- Restringimos SELECT en storage.objects a la carpeta propia del usuario
-- autenticado (necesario para upload con upsert) evitando enumerar carpetas ajenas.
drop policy if exists "avatars_public_read" on storage.objects;
drop policy if exists "avatars_select_own_folder" on storage.objects;
create policy "avatars_select_own_folder"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

drop policy if exists "avatars_insert_own_folder" on storage.objects;
create policy "avatars_insert_own_folder"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

drop policy if exists "avatars_update_own_folder" on storage.objects;
create policy "avatars_update_own_folder"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

drop policy if exists "avatars_delete_own_folder" on storage.objects;
create policy "avatars_delete_own_folder"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

-- =============================================================================
-- 7. Realtime
-- =============================================================================
-- Publica matches (modal "¡Match!") y messages (chat en vivo). Realtime aplica
-- RLS a postgres_changes, así que cada cliente solo recibe sus filas.
do $$
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'matches'
  ) then
    alter publication supabase_realtime add table public.matches;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages'
  ) then
    alter publication supabase_realtime add table public.messages;
  end if;
end;
$$;

commit;
