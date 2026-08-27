# SeatSurge

[![CI](https://github.com/tarunchopra1012/seatsurge/actions/workflows/ci.yml/badge.svg)](https://github.com/tarunchopra1012/seatsurge/actions/workflows/ci.yml)

A flash-sale event ticketing platform, built around one hard problem:
**thousands of buyers competing for a few hundred seats in the same second.**

That constraint is the point. It forces honest answers to questions a CRUD
demo never has to ask — how do you claim a seat atomically, release it when
the buyer walks away, charge exactly once when the payment provider retries
its webhook, and degrade gracefully when a broker or database is briefly
unreachable?

**Stack:** Nx monorepo · NestJS · React · MongoDB · Redis · Kafka (Redpanda
locally) · Stripe (test mode) · BullMQ

---

## Status

**Stage 1 of 11 is complete.** This is a foundation, not a finished product.
What exists today is verified and reproducible from a clean clone:

| Built                                                          | Not built yet                        |
| -------------------------------------------------------------- | ------------------------------------ |
| Nx monorepo — 3 apps, 3 libs, enforced dependency boundaries   | Domain model & persistence (stage 2) |
| Local infra: MongoDB replica set, Redis, Redpanda, one command | Auth (stage 3)                       |
| Boot-time environment validation (zod), failing loudly         | **Seat holds & concurrency (4)**     |
| CI: `nx affected -t lint test build`, green on a fresh clone   | Payments, outbox, jobs (5–7)         |

The concurrency work this project exists to demonstrate — atomic seat holds,
the transactional outbox, load-tested proof of no oversell — is **stages 4–6
and is not written yet.** This section will keep saying so until that changes.

## Run it

Requires **Node 24.18.0** (see [`.nvmrc`](.nvmrc)) and Docker. From a fresh
clone:

```bash
nvm use                   # or install the version in .nvmrc
npm run setup             # checks Node/Docker, installs, starts infra
npm run dev               # api + web + worker
```

`npm run setup` runs [`tools/bootstrap.sh`](tools/bootstrap.sh), which works
before `npm install` because it shells out to the script rather than a
`node_modules` binary — it is the one script you can run on a clean clone.
Everything below needs it (or `npm ci`) to have run first. The script blocks
until MongoDB, Redis and Redpanda all report healthy, so a green run means the
replica set is initiated and the broker is accepting clients. It is safe to
re-run after pulling changes to the lockfile or compose file.

If you'd rather do it by hand:

```bash
npm ci
cp .env.example .env
docker compose up -d      # MongoDB (replica set), Redis, Redpanda
docker compose ps         # wait for all three to report "healthy"
```

Run the apps individually when you want their logs separated:

```bash
npm run dev:api           # http://localhost:3000/api
npm run dev:web           # http://localhost:4200
npm run dev:worker        # no HTTP — logs and stays alive
```

Manage local infrastructure on its own:

```bash
npm run infra:up          # start MongoDB, Redis, Redpanda; wait for healthy
npm run infra:down        # stop them, keeping data
npm run infra:reset       # DESTRUCTIVE — drops volumes, then restarts clean
```

Run the backends as containers instead of on the host:

```bash
npm run app:up            # build images, start api + worker, wait for healthy
npm run app:logs          # follow both
npm run app:down          # remove the app containers, leave the databases alone
npm run app:clean         # the same, and delete the two built images
```

`app:down` names its two services deliberately. A bare `docker compose down`
would take the databases with it, and `-v` is worse: it removes every named
volume in the compose file, so it would drop `mongo-data` and `redpanda-data`
whether or not you scoped it to a service. The app containers mount no volumes
of their own, so there is nothing app-owned for it to clean up anyway. When you
do want the data gone, that is what `infra:reset` is for.

Both images come from the single [`Dockerfile`](Dockerfile) at the root, which
takes an `APP` build argument of `api` or `worker` — they build identically, so
one file covers both. It is a two-stage build: Nx compiles inside the builder,
and the runtime stage receives only `dist/apps/<app>` and its production
dependencies, running as the unprivileged `node` user. No source or toolchain
reaches the final image.

The two services sit behind a Compose profile, so `docker compose up` and the
`infra:*` scripts above still mean "just the backing services". Inside the
network the hostnames are the service names and Redpanda's internal listener is
`9092`, not the `19092` it advertises to the host — so the containers get their
own environment rather than reading `.env`, which holds host values.

`MONGO_URL` must keep `directConnection=true`. The replica set is initiated with
its member host as `localhost:27017`, so any client that performs topology
discovery from another container resolves that to its own loopback and fails to
connect.

`web` is deliberately not containerised. It is a static bundle rather than a
Node process, so it belongs in its own image when stage 8 needs one; until then
run it on the host with `npm run dev:web`.

Verify the whole workspace:

```bash
npm run verify            # lint + test + build across every project
```

CI runs `nx affected -t lint test build` — the same targets, narrowed to
projects touched by the branch. `affected` needs the base/head SHAs that
[`nrwl/nx-set-shas`](.github/workflows/ci.yml) supplies, so locally `verify`
covers everything instead.

Every script above is a thin wrapper over Nx (`npm run graph` opens the project
graph, `npm run format` formats the workspace); `npx nx <target> <project>`
works directly if you prefer.

**New to this repo?** [Developer onboarding](docs/onboarding.md) covers local
setup, how lint/commit/CI encode the conventions, and the Nx commands you will
actually use.

## Architecture

```
apps/
  api/        NestJS — HTTP API: catalog, auth, holds, checkout
  worker/     NestJS — Kafka consumers + BullMQ processors
  web/        React — browsing, live seat map, checkout
libs/
  domain/     framework-free business rules — no Nest, no React
  contracts/  event schemas + DTOs shared across apps
  nestjs/     shared Nest infrastructure (config, logging, health)
```

Three decisions here are deliberate and worth stating up front:

**The worker is a separate deployable on day one.** It scales on queue depth,
not request rate, and must restart without dropping HTTP traffic. Splitting it
now costs nothing; splitting it later is a refactor.

**`domain` and `contracts` are framework-free.** Business rules test without
booting a framework, and the dependency arrow only points inward — apps depend
on libs, libs never depend on apps. This is enforced by ESLint via
`@nx/enforce-module-boundaries`, so an illegal import fails `nx lint` rather
than surviving code review.

**MongoDB runs as a single-node replica set locally.** Multi-document
transactions require a replica set, and the stage-6 outbox pattern requires
those transactions. A standalone node would work fine right up until the point
it didn't.

## Design decisions

Architecture decision records live in [`docs/adr/`](docs/adr/) — context,
options actually considered, the decision, and what it costs. Rejected
alternatives are recorded with the real reason.

- [ADR-0001 — Monorepo and Nx](docs/adr/0001-monorepo-and-nx.md)
- [ADR-0002 — Redpanda for local Kafka](docs/adr/0002-local-kafka-redpanda.md)

## Roadmap

| Stage | Focus                                         | State    |
| ----- | --------------------------------------------- | -------- |
| 1     | Workspace & infrastructure bootstrap          | Complete |
| 2     | Domain model & data layer (MongoDB)           | Next     |
| 3     | Identity & access                             | Planned  |
| **4** | **Seat reservation & concurrency control** ⭐ | Planned  |
| 5     | Checkout & payments (Stripe, test mode)       | Planned  |
| 6     | Event-driven core (Kafka + outbox)            | Planned  |
| 7     | Background jobs (BullMQ)                      | Planned  |
| 8     | Frontend experience (React)                   | Planned  |
| 9     | Observability & operations                    | Planned  |
| 10    | Scale, resilience & the waiting room          | Planned  |
| 11    | Packaging & delivery                          | Planned  |

Every stage ships something demoable and leaves the repo presentable. Stage 4
is the one the rest of the project is arranged around.

## How this is built

Written by hand, with AI as a pair rather than an autopilot — the distinction,
and where the line sits, is documented in
[`docs/ai-workflow.md`](docs/ai-workflow.md).

## License

MIT
