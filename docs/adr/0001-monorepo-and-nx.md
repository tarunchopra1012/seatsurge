# ADR-0001: Monorepo managed with Nx

- **Date:** 2026-08-15
- **Status:** Accepted

## Context

SeatSurge is one product with three deployables: an HTTP API, a background
worker, and a React web client. They are not independent products. They share
domain rules, DTOs, and — from stage 6 — event schemas that both the producer
and the consumer must agree on exactly.

The failure mode I want to design against is **contract drift**: the API starts
publishing an event with a changed field, the worker still expects the old
shape, and nothing complains until something breaks in production. Whatever
structure I choose has to make that class of mistake visible at build time.

A second force: this is a solo project with limited time. CI that rebuilds
everything on every commit will get slower every stage until I stop trusting
it. Whatever I choose has to keep CI proportional to the size of the change.

## Options considered

**Polyrepo — one repository per deployable, shared code published as npm
packages.** This gives each service an independent release cadence, which
genuinely matters when separate teams own separate services. It is the wrong
shape here. A change to an event schema becomes: publish the contracts package,
bump it in the API repo, bump it in the worker repo, merge three pull requests
in the right order. Contract drift stops being a build error and becomes a
version-mismatch bug that only shows up at runtime. For one person building one
product, the coordination cost is pure loss.

**Monorepo with npm workspaces or Turborepo.** Both solve the packaging problem
— one checkout, one install, shared code imported directly. Turborepo adds task
caching, which is real value. What neither gives me is a project graph with
semantics: they know that tasks depend on tasks, but not that `apps/web` is a
frontend application that has no business importing backend infrastructure.
Architectural rules stay in my head, or in a document nobody reads.

**Monorepo with Nx.** Everything the above gives, plus a project graph that
tooling can reason about.

## Decision

Nx monorepo, with `apps/api`, `apps/worker`, `apps/web` and `libs/domain`,
`libs/contracts`, `libs/nestjs`.

The deciding factor is not the task runner — Turborepo has a good one. It is
the **project graph**, and the three things it makes possible:

1. **`nx affected`** — CI builds and tests only what the change actually
   touched, computed from the import graph rather than from changed paths. This
   is what keeps CI honest as the number of projects grows.
2. **Enforced module boundaries** — every project is tagged, and
   `@nx/enforce-module-boundaries` turns the architecture into lint errors. An
   import from `apps/web` into `libs/nestjs` fails `nx lint`. The rule is
   verified by deliberately breaking it, not assumed to work.
3. **Generators** — six projects stay structurally consistent because they were
   scaffolded the same way, not because I remembered to copy the conventions.

Splitting `worker` from `api` on day one is part of the same decision. The
worker scales on queue depth rather than request rate, and needs to restart
without dropping in-flight HTTP requests. Separating two empty Nest apps now is
free. Separating them at stage 7, once BullMQ processors are entangled with the
HTTP bootstrap, is a refactor.

## Consequences

**Easier.** Cross-cutting changes are one commit and one review — a schema
change and both sides of its usage move together, or CI fails. There is one
dependency version stream, so "works on my machine" narrows to an install
problem rather than a version-skew problem.

**Harder.** Tooling lock-in is real and accepted: project configuration,
executors and generators are Nx-shaped, and moving off Nx would mean rebuilding
the build layer. Independent release cadence is given up — everything ships from
one commit history. Nx also has genuine learning cost; when a generator flag is
wrong, `--help` is the truth, not the documentation I wrote a week earlier.

**The trap to avoid.** A monorepo without `nx affected` in CI is the worst of
both worlds — you pay the coordination cost of one repository and get none of
the rebate. If CI ever regresses to building everything, this decision has
stopped paying for itself.

**What would trigger revisiting this.** Separate teams owning separate services
with genuinely independent release schedules, or a deployable whose language or
build toolchain doesn't belong in a TypeScript workspace.
