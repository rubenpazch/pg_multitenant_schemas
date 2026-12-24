# pg_multitenant_schemas

Gema Ruby de multitenancy para Rails: **un schema de PostgreSQL por tenant**, elegido por subdominio. Es una biblioteca pura: no trae interfaz ni endpoints; eso lo pone la app que la usa.

> Repo **público** y gema publicada en RubyGems. No escribir aquí secretos ni detalles de las apps privadas que la usan.

Estado revisado el 2026-12-24: versión 0.3.6 publicada; en `main` local hay cambios sin commit (ver «Trabajo en curso»).

## Dónde encaja

| Proyecto (carpetas hermanas) | Papel | Uso de la gema |
| --- | --- | --- |
| `lbyte-app` | API de datos: usuarios y permisos dentro de cada tenant | `path: "../pg_multitenant_schemas"`; crea, migra y cambia de schema |
| `lbyte-platform` | API de control: super-admins y registro de tenants | La tiene en el Gemfile, pero no cambia de schema: pide a `lbyte-app` que lo cree |
| `single-spa-microfrontends` | Interfaz web | No la usa directamente; habla con las dos APIs |
| `lbyte-security` | App anterior (2025) | Su lock sigue en 0.2.3 con Ruby 3.4.3; esta versión exige Ruby >= 4.0 |

Como las apps la cargan por `path:`, **un cambio aquí las afecta al reiniciarlas**, sin publicar nada. El mapa completo, con puertos y contratos, está en `../single-spa-microfrontends/CLAUDE.md`.

## Mapa del código (`lib/pg_multitenant_schemas/`)

- `configuration.rb`: opciones y valores por defecto.
- `context.rb`: tenant y schema actuales en `Thread.current`; `switch_to_tenant`, `with_tenant { }`, `reset!`.
- `schema_switcher.rb`: el SQL (`SET search_path`, crear, borrar y listar schemas).
- `tenant_resolver.rb`: del host al subdominio y al tenant.
- `migrator.rb` + `migration_*.rb`: `setup_tenant`, `migrate_all`, `migrate_tenant`, `rollback_tenant`, `create_tenant_with_schema`.
- `rails/controller_concern.rb`: `before_action :resolve_tenant_context` y `after_action :reset_tenant_context`.
- `rails/railtie.rb`: middleware de desarrollo, concern, tareas rake y generadores.
- `rails/generators/`: `install`, `tenant_migration`, `admin_api`.
- `tasks/*.rake`: `tenants:list|status|migrate|setup|create|new|drop|rollback`.

## Comandos

Ruby 4.0.5 (`.ruby-version`, con rbenv).

```bash
bundle exec rspec                     # 224 pruebas; NO incluye las de integración
bundle exec rspec --tag integration   # 21 pruebas contra PostgreSQL real (base pg_multitenant_test, rol postgres)
bundle exec rubocop
```

`.rspec` excluye `:integration`, y casi todo lo demás usa dobles. Si tocas SQL, `search_path` o migraciones, corre **las dos**. Después corre también los specs de `../lbyte-app`, que la prueban dentro de Rails.

## Trabajo en curso (sin commit)

Está en `[Unreleased]` del CHANGELOG:

- Se elimina el motor de interfaz (`ui/`) y sus opciones. **Rompe compatibilidad.**
- Nuevo `tenant_migration_paths`, por defecto `["db/tenant_migrate"]`. **También rompe compatibilidad**, aunque el CHANGELOG lo lista solo como novedad: antes los tenants migraban desde `db/migrate`. Una app que quiera lo anterior debe declararlo, como hace `lbyte-app`.
- Nuevo `auto_insert_dev_middleware` y generador `admin_api`.

`lbyte-app` ya depende de estas opciones: **no funciona con la 0.3.6 publicada**.

Antes de publicar:

- [ ] 2 avisos de RuboCop en `spec/migrator_spec.rb:374` (`rubocop -a`); el CI de `main` los rechaza.
- [ ] `git add` de los archivos nuevos: el gemspec arma la gema con `git ls-files`, y un archivo sin agregar **no se empaqueta**.
- [ ] Subir versión como cambio incompatible (0.4.0) y cerrar la sección del CHANGELOG.
- [ ] Corregir requisitos del README: dice Ruby 3.0+ y pg 1.5; el gemspec exige Ruby >= 4.0 y pg ~> 1.6.

## Publicación

**Un push a `main` que cambie `lib/pg_multitenant_schemas/version.rb` publica en RubyGems.** Lo disparan dos workflows a la vez (`deploy.yml` y `release.yml`), así que uno puede fallar porque el otro ya publicó; conviene dejar uno. No subir la versión ni hacer push a `main` sin confirmarlo con el usuario.

## Cuidados al modificar

- `SchemaSwitcher.schema_exists?` interpola el nombre en el SQL sin escaparlo, y el nombre puede venir del host. Pendiente: usar `quote`. Mientras tanto, validar el subdominio antes (`/\A[a-z0-9_]+\z/`).
- El `search_path` queda **solo** con el schema del tenant, sin `public`: tablas compartidas y extensiones instaladas en `public` no se ven desde un tenant.
- El tenant se resuelve en un `before_action`. Todo lo que corre **antes o después** (middleware, callbacks con `prepend`) consulta `public`. Afecta a Devise y a la revocación de JWT.
- `reset_tenant_context` es un `after_action`: no corre si la acción lanza una excepción, y la conexión conserva el `search_path`.
- `Migrator.setup_all_tenants` y `create_tenant_with_schema` usan la constante `Tenant` directamente e ignoran `tenant_model_class`.
- La cookie/sesión `pg_multitenant_selected_schema` solo elige schema en desarrollo.

## Documentación

`docs/*.md` detalla cada componente (`docs/index.html` se publica en GitHub Pages). Los `.md` de la raíz sobre entregas y GitHub Actions (`DELIVERY_SUMMARY`, `READY_TO_RELEASE`, `RELEASE_*`, `GITHUB_ACTIONS_*`, `WORKFLOW_FIXES`) son notas históricas de julio de 2026: no tomarlas como estado actual.
