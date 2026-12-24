# Security: who can create and delete tenants

Creating a tenant creates a schema; deleting it drops the schema **with all the
customer's data**. This page explains what protects those operations, and what is
still up to your application.

> **Versions before 0.4.0:** 0.3.6 mounted a tenant dashboard at
> `/pg_multitenant_schemas` in every environment, **without authentication**.
> Anyone who could reach the app could list, create and delete tenants. Upgrade,
> or block that path in your proxy until you do.

## Layers

| Layer | Stops | Who provides it |
| --- | --- | --- |
| 1. No built-in endpoints | Reaching tenant management just by installing the gem | Gem |
| 2. Authentication and permissions | Strangers and users without the role | **Your app** |
| 3. `Lifecycle.authorize(actor:)` | An endpoint that forgot layer 2 | Gem |
| 4. Protected names | Dropping `public`, SQL in names, truncated names | Gem |
| 5. Database privileges | Code that got past everything else | **Your database** |

## The lifecycle guard

Creating, dropping and rolling back a tenant raises `UnauthorizedLifecycleError`
unless it runs inside `authorize`, with somebody responsible:

```ruby
PgMultitenantSchemas::Lifecycle.authorize(actor: current_admin) do
  PgMultitenantSchemas::Migrator.setup_tenant("acme")
end
```

- With no signed-in administrator `current_admin` is `nil`, and the call is denied.
  Never pass a constant such as `actor: "admin"` from an endpoint reachable by
  people: that switches the guard off.
- It covers `SchemaSwitcher`, `Context`, `Migrator` and the model callbacks. It is
  local to the thread and ends with the block.
- For a service, authenticate it first and then name it: `actor: "billing-service"`.
- Rake tasks run as `rake:<system user>`: whoever has a shell already has access.
- Migrating existing tenants and switching between them need no actor.

**What it does not do.** It is not authentication, and it does not contain an
attacker who already runs Ruby in your process. That is what layer 5 is for.

## Names

A tenant name must match `[a-zA-Z0-9_][a-zA-Z0-9_-]*` and fit in 63 bytes
(PostgreSQL cuts longer names, so two customers could end up in one schema).
`public`, `information_schema`, `pg_*` and the default schema can never be created
nor dropped as tenants. Names in `excluded_subdomains` cannot be created.

## Audit

Every operation is logged and published with `ActiveSupport::Notifications`:

```ruby
ActiveSupport::Notifications.subscribe(/\A(create|drop|rollback|denied)\.pg_multitenant_schemas\z/) do |name, _, _, _, payload|
  AuditEvent.create!(action: name.split(".").first, **payload.slice(:schema, :actor))
end
```

`denied` means some code tried without an actor: alert on it. Records are named by
class and id (`AdminUser#7`), so no personal data reaches the logs.

## Checklist for production

- [ ] Administrators are a separate model from the tenants' users, with a second factor.
- [ ] Sign-in is rate limited, and there are no seeded passwords.
- [ ] Tenant management is not reachable from the tenants' addresses; a VPN is better.
- [ ] An unknown host answers 404 instead of falling back to `public`.
- [ ] The database role of the web process cannot create schemas
      (`REVOKE CREATE ON DATABASE app FROM web`), and a separate process or role does
      the provisioning. Note that a role can always drop the schemas it owns.
- [ ] Backups are restored regularly: a dropped schema only comes back from one.
- [ ] `denied` events raise an alert.
