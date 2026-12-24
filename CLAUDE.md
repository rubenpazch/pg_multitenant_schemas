# pg_multitenant_schemas

Gema Ruby de multitenancy para Rails: **un schema de PostgreSQL por tenant**, elegido por subdominio. Es una biblioteca pura: no trae interfaz ni endpoints; eso lo pone la app que la usa.

> Repo **público** y gema publicada en RubyGems. No escribir aquí secretos ni detalles de las apps privadas que la usan.

Estado revisado el 2026-12-24: versión 0.3.6 publicada; 0.4.0 lista en la rama `feat/saas-base`.

## Dónde encaja

| Proyecto (carpetas hermanas) | Papel | Uso de la gema |
| --- | --- | --- |
| `lbyte-app` | API de datos: usuarios y permisos dentro de cada tenant | Desde la rama `feat/saas-base` en GitHub; crea, migra y cambia de schema |
| `lbyte-platform` | API de control: super-admins y registro de tenants | No la usa: pide a `lbyte-app` que lo cree |
| `single-spa-microfrontends` | Interfaz web | No la usa directamente; habla con las dos APIs |
| `lbyte-security` | App anterior (2025) | Su lock sigue en 0.2.3 con Ruby 3.4.3; esta versión exige Ruby >= 4.0 |

Para que un cambio llegue a `lbyte-app`: push de la rama y `bundle update pg_multitenant_schemas` allí. El mapa completo, con puertos y contratos, está en `../single-spa-microfrontends/CLAUDE.md`.

## Mapa del código (`lib/pg_multitenant_schemas/`)

- `configuration.rb`: opciones y valores por defecto.
- `context.rb`: tenant y schema actuales en `Thread.current`; `switch_to_tenant`, `with_tenant { }`, `reset!`.
- `schema_switcher.rb`: el SQL (`SET search_path`, crear, borrar y listar schemas).
- `tenant_resolver.rb`: del host al subdominio y al tenant.
- `migrator.rb` + `migration_*.rb`: `setup_tenant`, `migrate_all`, `migrate_tenant`, `rollback_tenant`, `create_tenant_with_schema`.
- `lifecycle.rb`: candado y auditoría de crear, borrar y revertir tenants.
- `rails/controller_concern.rb`: `before_action :resolve_tenant_context` y `after_action :reset_tenant_context`.
- `rails/railtie.rb`: middleware de desarrollo, concern, tareas rake y generadores.
- `rails/generators/`: `install`, `tenant_migration`, `admin_api`.
- `tasks/*.rake`: `tenants:list|status|migrate|setup|create|new|drop|rollback`.

## Comandos

Ruby 4.0.10 (`.ruby-version`, con rbenv).

```bash
bundle exec rspec                     # NO incluye las de integración
bundle exec rspec --tag integration   # 21 pruebas contra PostgreSQL real (base pg_multitenant_test, rol postgres)
bundle exec rubocop
```

`.rspec` excluye `:integration`, y casi todo lo demás usa dobles. Si tocas SQL, `search_path` o migraciones, corre **las dos**. Después corre también los specs de `../lbyte-app`, que la prueban dentro de Rails.

## Seguridad del ciclo de vida

Crear, borrar o revertir un tenant exige `Lifecycle.authorize(actor:)`; sin responsable, la gema lo niega. Toda vía nueva que cree o borre schemas debe pasar por `Lifecycle.perform`. Los specs corren con un actor; usa la etiqueta `:unauthorized` para probar sin él. Detalle: `docs/security.md`.

La 0.3.6 publicada trae un panel sin autenticación en `/pg_multitenant_schemas`; la 0.4.0 lo quita.

## Publicación

Un tag `vX.Y.Z` sobre `main` publica en RubyGems con Trusted Publishing (`release.yml`, entorno `release`). Fusionar **no** publica. Pasos en `RELEASE_STEPS.md`. No crear tags sin confirmarlo con el usuario.

## Cuidados al modificar

- Los nombres de schema pueden venir del host: todo SQL nuevo en `SchemaSwitcher` debe escaparlos.
- El `search_path` queda **solo** con el schema del tenant, sin `public`: tablas compartidas y extensiones instaladas en `public` no se ven desde un tenant.
- El tenant se resuelve en un `before_action`. Todo lo que corre **antes o después** (middleware, callbacks con `prepend`) consulta `public`. Afecta a Devise y a la revocación de JWT: con esos casos, resolver el tenant en un middleware anterior a Warden.
- `reset_tenant_context` es un `after_action`: no corre si la acción lanza una excepción, y la conexión conserva el `search_path`.
- `Migrator.setup_all_tenants` y `create_tenant_with_schema` usan la constante `Tenant` directamente e ignoran `tenant_model_class`.
- La cookie/sesión `pg_multitenant_selected_schema` solo elige schema en desarrollo.

## Documentación

`docs/*.md` detalla cada componente (`docs/index.html` se publica en GitHub Pages). Los `.md` de la raíz sobre entregas y GitHub Actions (`DELIVERY_SUMMARY`, `READY_TO_RELEASE`, `RELEASE_NOTES`, `GITHUB_ACTIONS_*`, `WORKFLOW_FIXES`) son notas históricas de julio de 2026: no tomarlas como estado actual.
