# Developer onboarding

This is the bootstrap of SeatSurge (stage 1 of 11): a working Nx workspace, local
infrastructure, boot-time config validation, and CI. Domain, auth, seat holds,
and payments are not here yet. Read this before writing code; treat
[`CLAUDE.md`](../CLAUDE.md) as the short ruleset tools and humans both follow.

Product context and the stage table live in the [README](../README.md). Why the
monorepo and Redpanda look the way they do is in [`docs/adr/`](adr/).

---

## 1. What you are looking at

```
apps/
  api/        NestJS HTTP API  →  http://localhost:3000/api
  worker/     NestJS process, no HTTP (Kafka + BullMQ later)
  web/        React + Vite     →  http://localhost:4200
libs/
  domain/     business rules — no Nest, no React
  contracts/  DTOs and (later) event schemas shared across apps
  nestjs/     shared Nest infrastructure (env validation today)
```

**Dependency direction:** apps depend on libs; libs never depend on apps.
`domain` and `contracts` stay framework-free. `web` must not import
`@seatsurge/nestjs`. ESLint enforces that via project tags (see [§3](#3-code-standards-and-how-they-are-enforced)).

Import shared code through path aliases from `tsconfig.base.json`:

| Alias                  | Library          |
| ---------------------- | ---------------- |
| `@seatsurge/domain`    | `libs/domain`    |
| `@seatsurge/contracts` | `libs/contracts` |
| `@seatsurge/nestjs`    | `libs/nestjs`    |

Use those names. Do not import via relative paths that cross project roots.

---

## 2. Run it on your machine

### Prerequisites

- **Node 24.18.0** — pinned in [`.nvmrc`](../.nvmrc). CI uses
  `node-version-file`, and `package-lock.json` is tied to the npm major that
  ships with this Node. A different major will make `npm ci` fail in a way that
  looks like a lockfile bug.
- **Docker** (Desktop or engine) running — MongoDB, Redis, and Redpanda come up
  via Compose.
- **nvm** (or equivalent) so `nvm use` matches `.nvmrc`.

### First clone

```bash
nvm use                   # install that version first if needed
npm run setup             # ./tools/bootstrap.sh
npm run dev               # api + web + worker
```

`npm run setup` is the one command that works on a clean clone (it is a shell
script, not a `node_modules` binary). It:

1. Checks Node against `.nvmrc` (same major required; exact patch preferred).
2. Checks that Docker is running.
3. Copies `.env.example` → `.env` if `.env` is missing.
4. Runs `npm ci`.
5. Runs `docker compose up -d --wait` and blocks until every service is
   **healthy**.

A green setup means Mongo’s replica set is initiated and Redpanda is accepting
clients. It is safe to re-run after pulling lockfile or Compose changes.

If you prefer the steps by hand:

```bash
npm ci
cp .env.example .env
docker compose up -d --wait
```

### What should be up

| Service  | From the host             | Notes                                                  |
| -------- | ------------------------- | ------------------------------------------------------ |
| API      | http://localhost:3000/api | Global prefix `api`; port from `PORT`                  |
| Web      | http://localhost:4200     | Vite                                                   |
| Worker   | no HTTP                   | Logs `Worker is running` and stays alive               |
| MongoDB  | `localhost:27017`         | Replica set `rs0` — do not switch to standalone        |
| Redis    | `localhost:6379`          |                                                        |
| Redpanda | `localhost:19092`         | Kafka protocol; in-compose clients use `redpanda:9092` |

Mongo must stay a **single-node replica set**. Multi-document transactions (the
stage-6 outbox) require it. Simplifying to a standalone node will look fine
until it does not.

Redpanda is a Kafka-API broker, not a Kafka-lookalike client. Application code
must speak the Kafka protocol through a standard client. Host processes use
`localhost:19092`; containers on the Compose network use `redpanda:9092`
(advertised listeners — see [ADR-0002](adr/0002-local-kafka-redpanda.md)).

### npm scripts (thin wrappers over Nx / Compose)

| Script                | What it does                                                     |
| --------------------- | ---------------------------------------------------------------- |
| `npm run setup`       | Bootstrap: Node/Docker checks, `npm ci`, infra `--wait`          |
| `npm run dev`         | `nx run-many -t serve -p api web worker --parallel=3`            |
| `npm run dev:api`     | `nx serve api`                                                   |
| `npm run dev:web`     | `nx serve web`                                                   |
| `npm run dev:worker`  | `nx serve worker`                                                |
| `npm run infra:up`    | Start Mongo, Redis, Redpanda; wait for healthy                   |
| `npm run infra:down`  | Stop containers, keep volumes                                    |
| `npm run infra:reset` | **Destructive** — `down -v` then up clean                        |
| `npm run lint`        | Lint every project                                               |
| `npm run test`        | Test every project                                               |
| `npm run build`       | Build every project                                              |
| `npm run verify`      | lint + test + build (what you run locally instead of `affected`) |
| `npm run graph`       | Open the project graph                                           |
| `npm run format`      | Prettier via `nx format:write`                                   |

Use `dev:api` / `dev:web` / `dev:worker` when you want logs in separate
terminals. The worker inspects on **port 9230** so it does not collide with the
API debugger.

### Environment

All configuration goes through Nest `ConfigService`. The API loads
`ConfigModule.forRoot` with `validate: validateEnv` from `@seatsurge/nestjs`.
Missing or invalid vars fail **at boot** with a zod issue list — they must not
fail later in a handler.

Current vars (`.env.example`):

```
PORT=3000
MONGO_URL=mongodb://localhost:27017/seatsurge?replicaSet=rs0&directConnection=true
REDIS_URL=redis://localhost:6379
KAFKA_BROKERS=localhost:19092
```

When you add a variable, in the **same commit**:

1. Add it to `.env.example` with a comment.
2. Add it to the zod schema in `libs/nestjs/src/lib/config/env.validation.ts`
   in the stage that actually consumes it — not earlier.

Do not read `process.env` in feature code.

---

## 3. Code standards and how they are enforced

You do not need to memorize a style guide. The repo fails the same way locally
and in CI. Run `npm run verify` before you push.

### Architecture (module boundaries)

Every project has tags in `project.json`. Root `eslint.config.mjs` turns them
into errors via `@nx/enforce-module-boundaries`:

| Source tag       | May depend on                    | Meaning                                    |
| ---------------- | -------------------------------- | ------------------------------------------ |
| `type:app`       | `type:lib` only                  | Nothing imports an app                     |
| `scope:frontend` | `scope:shared`, `scope:frontend` | Web never imports Nest infra               |
| `scope:backend`  | `scope:shared`, `scope:backend`  | API/worker/nestjs stay off the UI          |
| `scope:shared`   | `scope:shared` only              | `domain` / `contracts` stay framework-free |

Current tags:

- `api`, `worker` — `type:app`, `scope:backend`
- `web` — `type:app`, `scope:frontend`
- `domain`, `contracts` — `type:lib`, `scope:shared`
- `nestjs` — `type:lib`, `scope:backend`

An illegal import fails `nx lint`. Do not weaken `depConstraints` to make a
change compile — that is a design discussion, then an ADR.

### Formatting

- Prettier: `singleQuote: true` (`.prettierrc`).
- `npx nx format:write` or `npm run format`.
- Husky **pre-commit** runs lint-staged, which formats staged
  `ts/tsx/js/mjs/json/md/yml/yaml` via `nx format:write --files`.

### Lint

- ESLint 9 flat config. Root file plus a thin `eslint.config.mjs` per project.
- `web` also loads `@nx/eslint-plugin` React presets (hooks, jsx-a11y, etc.).
- Run `npx nx lint <project>` or `npm run lint`.

### Tests

| Projects              | Runner | Files                           |
| --------------------- | ------ | ------------------------------- |
| `api`, `worker`, libs | Jest   | `*.spec.ts` / `*.test.ts`       |
| `web`                 | Vitest | same glob under `src` / `tests` |

Nest tests use `@nestjs/testing`. The worker has no HTTP server — do not add
controllers or e2e HTTP tests there. `createApplicationContext` is the worker
bootstrap; a keep-alive timer holds the process open until SIGINT/SIGTERM
(until Kafka/BullMQ hold the loop themselves).

`nx.json` sets `passWithNoTests: true` so empty libs do not fail `test`.

### TypeScript

App `tsconfig.app.json` files enable `strictNullChecks`, `noImplicitAny`, and
related flags even though `tsconfig.base.json` has `"strict": false`. Match
that bar in new Nest code. Specs live in `tsconfig.spec.json` and are excluded
from the app compile.

### Commits

- **Conventional Commits** (`feat`, `fix`, `chore`, `docs`, `ci`, …) with an
  optional scope, e.g. `fix(apps): …`, `chore(repo): …`.
- Husky **commit-msg** runs commitlint (`@commitlint/config-conventional`).
- No AI co-author trailers.
- Do not skip hooks (`--no-verify`) unless there is an explicit, temporary
  reason.

### CI

[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) on `main` and every
PR:

1. Checkout with `fetch-depth: 0` (needed for `affected`).
2. Node from `.nvmrc`.
3. `npm ci`.
4. `nrwl/nx-set-shas`.
5. `npx nx affected -t lint test build`.

`affected` needs the base/head SHAs CI injects. Locally, run `npm run verify`
(all projects) instead of guessing SHAs.

### How we add code (not by hand-rolling project files)

- Scaffold with `nx g` generators. Do not copy `project.json` / tsconfig /
  eslint files by hand unless a generator cannot do the job.
- Before flags: `npx nx g <generator> --help` — do not guess.
- New apps/libs need the right **tags** or boundary lint is fiction.
- Irreversible decisions get an ADR in `docs/adr/` using
  [`template.md`](adr/template.md).
- Stay on the current stage. Do not build seat holds, Stripe, or outbox “while
  we are here.”
- Propose before large dumps.

### Node and the lockfile

If you change Node (`.nvmrc`) or npm major, change **both** and regenerate
`package-lock.json` in the same commit. CI will otherwise fail `npm ci`.

---

## 4. Nx commands

Always go through Nx (`npx nx …` or the npm scripts above). Do not invoke
webpack, jest, vitest, or eslint on a project directly.

### Discover

```bash
npx nx show projects
npx nx show project api          # targets, tags, source root
npx nx graph                     # same as npm run graph
npx nx --help
npx nx serve --help              # never guess flags
```

### Per project

Substitute `api`, `worker`, `web`, `domain`, `contracts`, or `nestjs`:

```bash
npx nx serve api                 # also: worker, web
npx nx build api
npx nx lint api
npx nx test api
npx nx typecheck api
```

`web` also has Vite `dev` / `preview` / `serve-static` (plugin-inferred). Nest
apps additionally have `prune` / `prune-lockfile` / `copy-workspace-modules`
for a later deployable artifact — you will not need them day to day.

Run a named configuration:

```bash
npx nx serve api --configuration=development
```

### Many projects

```bash
npx nx run-many -t lint
npx nx run-many -t test
npx nx run-many -t build
npx nx run-many -t lint test build          # npm run verify
npx nx run-many -t serve -p api web worker --parallel=3
```

### Affected (what CI runs)

```bash
npx nx affected -t lint test build
```

Locally this only works if git can see a base (typically `main`). If it reports
nothing or everything, use `run-many` / `verify` instead.

Useful extras:

```bash
npx nx affected:graph
npx nx format:check
npx nx format:write
npx nx reset                     # clear the Nx cache if a target looks stuck
```

### Generators

```bash
npx nx g @nx/nest:library --help
npx nx g @nx/nest:service --help
npx nx g @nx/react:component --help
npx nx list                      # installed plugins
```

React apps in this workspace: CSS, ESLint, Vite (see `nx.json` `generators`).
After generating, set tags and confirm `nx lint` still encodes the architecture.

### Cache and the graph

Nx caches `lint` / `test` / `build`. A second `verify` with no file changes
should be fast. `nx reset` if cache and disk disagree.

`nx graph` is the picture of “who may import whom.” If a new library does not
appear, the generator or `project.json` was skipped.

---

## 5. Day-to-day checklist

1. `nvm use` and Docker running.
2. `npm run setup` (or `infra:up` if deps are already installed).
3. `npm run dev` or a single `dev:*` script.
4. Change code; keep imports inside the tag rules.
5. `npx nx test <project>` for what you touched; `npm run verify` before a PR.
6. Commit with a conventional message; let hooks format and lint the message.

If the API dies immediately, read the zod error — `.env` is missing a key or
does not match `env.validation.ts`. If Compose never goes healthy, `docker
compose ps` and the Mongo/Redpanda healthchecks; replica-set init happens in
the Mongo healthcheck, not in app code.

---

## 6. Further reading

- [README](../README.md) — product intent, stage table, short run instructions
- [CLAUDE.md](../CLAUDE.md) — working agreement (boundaries, env vars, worker, Node)
- [ADR-0001](adr/0001-monorepo-and-nx.md) — why Nx, why a separate worker
- [ADR-0002](adr/0002-local-kafka-redpanda.md) — why Redpanda, advertised listeners
- [AI workflow](ai-workflow.md) — how this repo uses assistants
