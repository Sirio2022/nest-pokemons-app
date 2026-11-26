# syntax=docker/dockerfile:1

# ---------------------------------------------------------------
# Base image: installs the pnpm version pinned in package.json.
# Corepack is intentionally NOT used: pnpm recommends against it
# (it runs pnpm through a Node.js shim on every call and is no
# longer bundled with Node). The exact version is read from the
# `packageManager` field so there is a single source of truth.
# ---------------------------------------------------------------
FROM node:24-alpine AS base
WORKDIR /usr/src/app
COPY package.json ./
RUN npm install -g "pnpm@$(node -e 'console.log(require("./package.json").packageManager.split("@")[1])')"

# ---------------------------------------------------------------
# Dependencies (dev + prod, required to compile TypeScript)
# pnpm-workspace.yaml must be copied because it holds `allowBuilds`
# ---------------------------------------------------------------
FROM base AS deps
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

# ---------------------------------------------------------------
# Build the NestJS app (output: dist/, including dist/public)
# ---------------------------------------------------------------
FROM base AS build
COPY --from=deps /usr/src/app/node_modules ./node_modules
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml nest-cli.json tsconfig.json tsconfig.build.json ./
COPY src ./src
COPY public ./public
RUN pnpm build

# ---------------------------------------------------------------
# Production dependencies only
# ---------------------------------------------------------------
FROM base AS prod-deps
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile --prod

# ---------------------------------------------------------------
# Runtime: minimal image, no build tools nor dev dependencies
# ---------------------------------------------------------------
FROM node:24-alpine AS runtime
ENV NODE_ENV=production
WORKDIR /usr/src/app
COPY --from=prod-deps /usr/src/app/node_modules ./node_modules
COPY --from=build /usr/src/app/dist ./dist
COPY package.json ./
USER node
EXPOSE 3002
CMD ["node", "dist/src/main.js"]
