# AI-Assisted Workflow

This project is deliberately built _with_ AI assistance and _without_ AI
autopilot. That distinction is the reason this document exists — anyone reading
this repo should know exactly where the line sits.

**Planning.** Each stage is designed in conversation with an AI assistant
(Claude): scope, depth levels, the failure modes the stage has to handle, and
the design questions it should leave me able to answer. Those plans are
reviewed and edited by hand before any code exists. Where a plan was wrong, the
plan changed — the walkthrough documents are not treated as authoritative over
the actual CLI or the actual error message.

**Implementation.** Written by hand, with AI as a pair rather than a generator:
discovering Nx generator flags via the Nx MCP server, drafting ADRs, thinking
through test cases ("what concurrent-access cases would break this?"), and
diagnosing errors. `CLAUDE.md` at the repo root encodes the conventions AI
tools must follow in this repository, and is itself part of the engineering —
directing AI well is a skill this repo demonstrates on purpose.

**Where the line is.** Architecture decisions are mine, and the ADRs in
[`docs/adr/`](adr/) record the reasoning I can defend under questioning. If I
could not explain a piece of this codebase at a whiteboard, it does not belong
in it. AI is used to move faster through work I understand, not to produce work
I don't.

**Tooling.** MCP servers join as they earn their place — Nx (stage 1, workspace
queries), MongoDB (stage 2, schema and query inspection), Stripe (stage 5,
test-mode payment flows).
