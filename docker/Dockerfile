# ── Stage 1: Install dependencies ─────────────────────────────
# We use a "builder" stage to install npm packages.
# This keeps the final image clean (no npm cache, no dev tools).
FROM node:18-alpine AS builder

WORKDIR /app

# Copy package files FIRST for Docker layer caching.
# If package.json hasn't changed → Docker skips npm install!
# This makes builds ~3x faster on subsequent runs.
COPY package*.json ./

# npm ci = strict, reproducible install from package-lock.json
# --only=production = skip jest, supertest (not needed at runtime)
RUN npm ci --only=production

# ── Stage 2: Lean production image ────────────────────────────
# Start fresh from the base image (no builder tools included)
FROM node:18-alpine

# Security: never run as root inside a container!
# Create a dedicated non-root user for our app.
RUN addgroup -S appgroup && adduser -S appuser -G appgroup

WORKDIR /app

# Copy installed packages from Stage 1
COPY --from=builder /app/node_modules ./node_modules

# Copy application source code
COPY app/ ./

# Copy migrations (needed by db.js at startup)
COPY app/migrations app/migrations

# Give our safe user ownership of the files
RUN chown -R appuser:appgroup /app
USER appuser

# Tell Docker our app listens on port 3000
EXPOSE 3000

# Inject build information (set by CI/CD pipeline)
ARG  APP_VERSION=1.0.0
ARG  BUILD_DATE
ARG  GIT_COMMIT
ENV  APP_VERSION=${APP_VERSION}
ENV  NODE_ENV=production

# OCI labels = metadata about the image
LABEL org.opencontainers.image.title="employee-management-system"
LABEL org.opencontainers.image.version="${APP_VERSION}"
LABEL org.opencontainers.image.created="${BUILD_DATE}"

# Kubernetes calls this every 30s
# If it fails 3 times in a row → pod is restarted automatically!
HEALTHCHECK --interval=30s --timeout=5s \
  --start-period=15s --retries=3 \
  CMD wget -qO- http://localhost:3000/health || exit 1

CMD ["node", "index.js"]
