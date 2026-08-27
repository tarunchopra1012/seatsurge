# syntax=docker/dockerfile:1

# One image definition for both Node backends. Pick which with --build-arg APP=api
# or APP=worker; they build identically, so duplicating this file per app would
# only create two things to keep in sync.
#
# The web app is deliberately not here. It is a static bundle served by a web
# server, not a Node process, so it belongs in its own image when stage 8 needs it.

# Pinned to .nvmrc. If you bump that file, bump this line in the same commit —
# the lockfile is tied to the npm major that ships with this Node version.
ARG NODE_VERSION=24.18.0

# ── Builder ─────────────────────────────────────────────────────────────
FROM node:${NODE_VERSION}-alpine AS builder

WORKDIR /workspace

# Dependencies change far less often than source, so install them in their own
# layer. Editing a .ts file then rebuilds without re-running npm ci.
COPY package.json package-lock.json ./
RUN npm ci

COPY . .

ARG APP
RUN test -n "$APP" || (echo "APP build argument is required (api or worker)" && exit 1)

# The webpack config sets generatePackageJson, so the build emits a package.json
# holding only the runtime dependencies webpack left external, plus a matching
# package-lock.json. That pair is what the runtime stage installs, which keeps the
# workspace's devDependencies out of the final image.
#
# Nx's own `prune` target would be the idiomatic way to do this, but it requires
# each app to carry its own package.json and neither app does, so it fails here
# exactly as it does on the host.
RUN npx nx build "$APP"

# ── Runtime ─────────────────────────────────────────────────────────────
FROM node:${NODE_VERSION}-alpine AS runtime

ENV NODE_ENV=production

WORKDIR /app

ARG APP

# Only the built output and its pruned manifests cross the stage boundary. No
# source, no Nx, no toolchain.
COPY --from=builder /workspace/dist/apps/${APP}/ ./

RUN npm ci --omit=dev && npm cache clean --force

# node:alpine ships an unprivileged `node` user. Own the files as that user and
# drop to it, so a compromised process cannot write to its own code.
RUN chown -R node:node /app
USER node

# Fail fast and loudly rather than restarting into a broken state.
ENV NODE_OPTIONS=--unhandled-rejections=strict

CMD ["node", "main.js"]
