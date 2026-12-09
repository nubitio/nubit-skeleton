# Agent guide — Nubit skeleton

Full-stack admin starter: Symfony 7.4 + API Platform 4 (backend) and React 19
+ `@nubitio/react-admin` (frontend). CRUD screens are **generated from the API
docs** — adding a feature means defining a PHP entity, not building UI.

> Detailed workflow, templates and gotchas: the **nubit-stack skill** from the
> `nubit-engineering` plugin ([nubitio/agent-skills](https://github.com/nubitio/agent-skills)):
> install it once per machine for Claude Code, Codex or OpenCode (see its README).
> Read it before adding resources or touching auth.

## Commands

```bash
docker compose up -d --build                                  # full stack
docker compose exec app php bin/console doctrine:migrations:diff --no-interaction
docker compose exec app php bin/console doctrine:migrations:migrate --no-interaction
docker compose exec app php bin/console app:seed --admin-email=you@example.com --admin-password='unique-password-16-bytes-minimum'
docker compose exec app php bin/console cache:clear
docker compose exec app php bin/console nubit:discover          # list resources, routes, workflows
docker compose exec app php bin/console app:doctor --strict     # reject template secrets before deployment
cd frontend && corepack pnpm dev                              # or use the compose `frontend` service
cd frontend && corepack pnpm build                            # tsc + vite build
docker compose exec app php vendor/bin/phpunit                # internal-stack contract tests
```

URLs: app/API http://localhost:8000 · React http://localhost:5173 · Mercure http://localhost:3000

## Map

| Path | What |
| --- | --- |
| `src/Entity/Product.php` | Reference entity — copy its pattern for new resources |
| `src/Command/SeedCommand.php` | Demo data |
| `config/packages/security.yaml` | Firewall + access control (JWT authenticator from the bundle) |
| `config/packages/nubit_admin.yaml` | `app_profile`, auth TTLs, cookie flags — and every optional module, all off |
| `frontend/src/App.tsx` | `createNubitApp()` — menú/rutas declarativos; DevTools panel on localhost |
| `nubit-react/docs/architecture/` | Pipeline, field rules, tiers, breakpoints (symlink or sibling repo) |
| `docs/platform-rollout.md` | Phased privacy, telemetry, analytics and feature-flag adoption |
| `frontend/src/pages/ProductsPage.tsx` | The reference page — `defineResource` + `SchemaCrudPage` |

## This template is a blank canvas

It ships one resource (`Product`), single-tenant, with every optional module
off — media, audit, export, notifications, backups, analytics, OIDC. Do not
enable one to demonstrate it; enable it when the product needs it, and add the
migration it requires (`doctrine:migrations:diff` writes it for you).

**Multi-tenancy is one of those features, not a foundation.** There is no
tenant context, no Organization entity and no capability voter in this
codebase — do not assume any of them. Adding it means
`composer require nubitio/tenant-bundle`, enabling `nubit_tenant`, and marking
tenant-owned entities with `TenantOwnedInterface` + `TenantOwnedTrait`.

Master-detail, sequences, workflows and audit trails all work on this stack;
the nubit-stack skill has a worked example of each.

## Conventions

- PHP ≥ 8.4, `declare(strict_types=1)`, fluent setters (`setX(): static`).
- Entities expose `#[ApiResource]` + `#[ApiFilter(DataGridFilter::class)]` +
  `x-crud` hints per property; validation via `#[Assert\*]`.
- Frontend styling uses the `@nubitio/ui` CSS tokens (`var(--surface-1)`,
  `var(--text-secondary)`, …) — never hardcode colors; dark mode must keep working.
- Spanish UI? Wrap the app in `UiStringsProvider strings={ES_UI_STRINGS}` and
  set `lng: 'es'` in `frontend/src/i18n.ts`.
- Don't edit `vendor/` or `frontend/node_modules/`; library changes belong in
  [nubit-react](https://github.com/nubitio/nubit-react) /
  [nubit-symfony](https://github.com/nubitio/nubit-symfony).

## Verification bar for any change

Backend: `docker compose exec app php bin/console lint:container` + the curl
round-trip in the skill (login → filtered grid query → `X-Total-Count`).
Frontend: `corepack pnpm build` (includes `tsc --noEmit`) + check the page in
the browser, light and dark.
