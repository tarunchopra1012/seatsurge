# ADR-0002: Redpanda as the local Kafka-compatible broker

- **Date:** 2026-08-15
- **Status:** Accepted

## Context

From stage 6, SeatSurge publishes domain events through a transactional outbox
and consumes them in the worker. That needs a Kafka-API broker running in two
places: on my machine during development, and inside CI for integration tests
via Testcontainers.

Two constraints shape the choice. The broker starts and stops constantly during
development, so startup time is a cost I pay dozens of times a day. And I want
to be able to say "this project uses Kafka" in an interview without it being a
stretch — which means the application code must speak the real Kafka protocol,
not a lookalike API.

## Options considered

**Apache Kafka, KRaft mode.** The actual thing, no ZooKeeper. Unambiguously
correct, and the closest match to what would run in production. The cost is
weight: a JVM process, meaningfully more memory, and slower startup — paid on
every `docker compose up` and every integration test run in CI.

**Redpanda.** A single native binary that implements the Kafka protocol. No
JVM, no ZooKeeper, fast startup, and `rpk` is a better local CLI than the
Kafka shell scripts. It is a different implementation, so it is not
bit-for-bit Kafka: behaviour at the edges can differ, and it has features Kafka
does not.

**A managed cloud Kafka for development.** Rejected quickly. It makes local
development depend on network and a credential, breaks offline work, and
introduces cost and setup friction to a project whose whole point is that it
starts with one command.

## Decision

Redpanda locally and in integration tests, via docker-compose.

The reasoning that makes this safe: **the application only ever speaks the
Kafka wire protocol through a standard Kafka client library.** Nothing in
`apps/` or `libs/` knows which broker is on the other end. The broker is a
connection string. Moving to managed Kafka (MSK, Confluent) is a configuration
change, not a code change — which is exactly the claim I want to be able to
make and defend.

The compose file splits the listeners deliberately:

```
--kafka-addr=internal://0.0.0.0:9092,external://0.0.0.0:19092
--advertise-kafka-addr=internal://redpanda:9092,external://localhost:19092
```

This is the classic Kafka networking trap, solved up front rather than
debugged later. A Kafka client's first connection is to a bootstrap address,
but the broker then hands back an **advertised** address for the client to
continue on. If the broker advertises `redpanda:9092` to a process running on
the host, the bootstrap succeeds and every subsequent operation fails with a
resolution error that looks nothing like its cause. Clients inside the compose
network use `redpanda:9092`; processes on the host use `localhost:19092`.

## Consequences

**Easier.** The full stack starts in seconds, so integration tests against a
real broker stay cheap enough that I actually run them. CI does not need a JVM.
`rpk` makes inspecting topics and consumer groups a one-liner.

**Harder — and this is the constraint to hold.** I must not use any
Redpanda-specific feature, or the swap-for-Kafka claim quietly becomes false.
Anything beyond standard Kafka client semantics is off-limits. There is also a
residual risk that Redpanda and Kafka differ in behaviour under some edge case
I never exercise locally — a real gap, and the honest answer to the interview
question "how do you know it works on real Kafka?" is that a pre-production
environment running managed Kafka would be the place to find out.

**What would trigger revisiting this.** Needing a Kafka feature Redpanda does
not implement, or reaching the point of running a staging environment — at
which point staging should run the same managed Kafka as production, and
Redpanda stays a local-development convenience only.
