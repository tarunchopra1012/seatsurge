# SeatSurge — Working Agreement

Nx monorepo: `apps/api` + `apps/worker` (NestJS), `apps/web` (React),
`libs/domain` + `libs/contracts` (framework-free TS), `libs/nestjs` (shared
Nest infra). Local infra via docker-compose: MongoDB single-node replica set
(transactions require it — do not "simplify" to a standalone node), Redis,
Redpanda (Kafka API).

## Rules

- Run tasks through Nx (`npx nx <target>`), never the underlying tool
  directly. Never guess CLI flags — check `--help` or the Nx docs first.
- Scaffold with `nx g` generators; don't hand-roll project files.
- All configuration flows through `ConfigService`; new env vars are added to
  `.env.example` (with a comment) and to the zod schema in `libs/nestjs`
  **in the stage that consumes them**, in the same commit.
- `libs/domain` and `libs/contracts` stay framework-free. Apps depend on libs;
  libs never depend on apps. Boundaries are enforced by
  `@nx/enforce-module-boundaries` — if a change needs the rule relaxed, that
  is a design discussion, not a config edit.
- Every irreversible decision gets an ADR in `docs/adr/` (use `template.md`).
  Follow the staged plan; don't build ahead of the current stage.
- The worker has no HTTP server (`createApplicationContext`); don't add
  controllers to it.
- The Node version is pinned in `.nvmrc` and CI reads it via
  `node-version-file`. `package-lock.json` is tied to that npm major — if you
  change one, change both, and regenerate the lockfile in the same commit.
- Conventional commits. No AI co-author trailers.
- Propose before implementing; no large unsolicited code dumps.
