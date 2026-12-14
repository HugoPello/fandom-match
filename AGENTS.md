# AGENTS.md — Flujo de Desarrollo Agéntico

Este documento define las reglas, roles y flujo de trabajo para todos los agentes que participen en **Fandom Match**.

---

## 1. Roles y Modelos

| Rol | Responsable | Configuración por defecto | Responsabilidad |
| --- | --- | --- | --- |
| **Tech Lead / Owner** | Usuario | Humano | Aprueba planes antes de implementar, resuelve decisiones de producto/arquitectura y ejecuta **todos** los `git commit`, `git merge` y `git push`. |
| **Orquestador** | Hilo principal | Hilo activo | Desglosa fases en subtareas sin solapamiento, propone planes al usuario, delega en `worktree` cuando hay paralelismo, coordina revisión cruzada, integra cambios, ejecuta validaciones y actualiza `PLAN.md`. |
| **Implementador A (Gemini)** | Subagente Gemini | `antigravity` · `gemini-4-neon` (`thought_level: medium`) | Implementa las subtareas asignadas a la familia Gemini. |
| **Implementador B (Claude)** | Subagente Claude | `claudeAgent` · `claude-opus-5-5` (`effort: medium`) | Implementa las subtareas asignadas a la familia Claude. |
| **Revisor A (Gemini)** | Subagente Gemini | `antigravity` · `gemini-4-hydrogen` (`thought_level: high`) | Revisa en modo solo lectura las entregas implementadas por Claude. |
| **Revisor B (Claude)** | Subagente Claude | `claudeAgent` · `claude-sonnet-5-5` (`effort: medium`) | Revisa en modo solo lectura las entregas implementadas por Gemini. |

### Regla de revisión cruzada obligatoria
- Si **implementa Gemini 4 Neon (`thought_level: medium`)** → **revisa Claude Sonnet 5.5 (`effort: medium`)**.
- Si **implementa Claude Opus 5.5 (`effort: medium`)** → **revisa Gemini 4 Hydrogen (`thought_level: high`)**.

---

## 2. Reglas inquebrantables para todos los agentes

1. **Prohibido hacer commits o push:** Ningún agente (ni orquestador, ni implementador, ni revisor) debe ejecutar `git commit`, `git push`, `git tag` ni `git rebase`. El control del historial de Git pertenece exclusivamente al usuario.
2. **Aprobación previa del plan:** No se inicia código de una fase o bloque nuevo sin que el usuario apruebe el mini-plan propuesto por el Orquestador.
3. **Propiedad exclusiva de archivos en paralelo:** Cuando dos implementadores corren en paralelo (cada uno en su `worktree`), sus listas de archivos permitidos deben ser disjuntas para evitar conflictos al integrar.
4. **Revisión de solo lectura:** Los agentes con rol `review` no modifican código; analizan el brief + diff y devuelven hallazgos clasificados en:
   - `Blocker`: bug, fallo de seguridad/RLS, rotura de compilación o incumplimiento del plan.
   - `Importante`: deuda técnica clara, edge case relevante sin cubrir o problema de mantenibilidad.
   - `Sugerencia`: mejora menor u opcional.
5. **Sin secretos en código ni prompts:** Nunca escribir claves reales en archivos versionados ni pasarlas en briefs de delegación. Usar `.env.example` con placeholders y `--dart-define` / variables de entorno locales.
6. **Seguimiento de progreso:** `PLAN.md` es la fuente de verdad del alcance y progreso por fases; el Orquestador marca los ítems completados al cerrar cada entrega.

---

## 3. Ciclo operativo por fase

1. **Mini-plan de fase:** El Orquestador presenta subtareas, asignación de archivos, modo de aislamiento (`worktree` vs `shared`) y par Implementador ↔ Revisor.
2. **Aprobación del usuario ( + commit base si aplica):** Nota técnica: los `worktree` nacen del último commit (`HEAD`), por lo que conviene tener commiteados los cambios previos antes de abrir tareas paralelas en `worktree`.
3. **Implementación:** Se lanzan las delegaciones (`role: "implementation"`).
4. **Revisión cruzada:** Por cada tarea terminada, se lanza una delegación limpia (`role: "review"`) en el modelo de la familia opuesta.
5. **Corrección e integración:**
   - Hallazgos menores: los resuelve directamente el Orquestador.
   - `Blockers` o cambios grandes: se corrigen y pasan una re-revisión acotada.
   - El Orquestador integra los cambios de los worktrees en el workspace principal y ejecuta checks (`dart analyze`, `flutter test`, validación SQL).
6. **Entrega al usuario:** Resumen conciso de archivos creados/modificados, resultado de la revisión cruzada y estado de `PLAN.md`, listo para que el usuario revise y haga `git commit`.

---

## 4. Convenciones técnicas del proyecto

- **Estructura del repo:**
  - `app/`: Proyecto Flutter (`flutter_riverpod`, `go_router`, `supabase_flutter`), arquitectura feature-first (`lib/core/` + `lib/features/{auth,profile,discovery,chat}`).
  - `supabase/`: Esquema PostgreSQL (`migrations/`), políticas RLS en todas las tablas y datos iniciales (`seed.sql`).
  - `PLAN.md`: Roadmap y checklist vivo de progreso.
  - `AGENTS.md`: Este documento de flujo agéntico.
- **Entorno local:**
  - Flutter SDK: `C:\Users\hugop\Documents\flutter\bin` (`flutter.bat` / `dart.bat`).
- **Calidad mínima por entrega:**
  - Código Dart tipado, sin warnings en `dart analyze` y tests unitarios para lógica de dominio.
  - SQL idempotente o transaccional en migraciones, con RLS activado explícitamente en cada tabla creada.
