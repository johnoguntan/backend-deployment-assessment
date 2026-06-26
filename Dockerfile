# =============================================================================
# Dockerfile — MuchToDo Go backend
# -----------------------------------------------------------------------------
# Multi-stage build:
#   Stage 1 (builder): clones the pinned app commit and compiles a static binary
#   Stage 2 (runtime): minimal Alpine image, non-root user, HEALTHCHECK
#
# The Go module lives in a subdirectory of the app repo
# (Server/MuchToDo, module github.com/Innocent9712/much-to-do/Server/MuchToDo),
# so the build clones the repo itself rather than relying on a local context.
# This keeps the build reproducible and free of context/path coupling.
# =============================================================================

# ----------------------------- Stage 1: build --------------------------------
FROM golang:1.25-alpine AS builder

# git + certs are needed to clone the repo and fetch Go modules over HTTPS.
RUN apk add --no-cache git ca-certificates

WORKDIR /src

# App repository and the commit to build (override at build time if needed:
#   docker build --build-arg APP_REF=<sha-or-branch> ...)
ARG APP_REPO=https://github.com/Innocent9712/much-to-do.git
ARG APP_REF=c483fda7d1c1f6c996a95de5343cba026e932706

RUN git clone "${APP_REPO}" repo \
  && cd repo \
  && git checkout "${APP_REF}"

WORKDIR /src/repo/Server/MuchToDo

# Download dependencies first (cached layer when go.mod/go.sum are unchanged).
RUN go mod download

# Build a fully static binary (CGO disabled) so it runs on a minimal image.
RUN CGO_ENABLED=0 GOOS=linux go build \
  -ldflags="-s -w" \
  -o /out/much-to-do ./cmd/api/main.go

# ---------------------------- Stage 2: runtime -------------------------------
FROM alpine:3.20

# wget (busybox, bundled) is used by the HEALTHCHECK; certs for any TLS egress.
RUN apk add --no-cache ca-certificates wget \
  && addgroup -S app \
  && adduser -S -G app app

WORKDIR /app

# Copy only what we need: the compiled binary and the entrypoint.
COPY --from=builder /out/much-to-do /app/much-to-do
COPY entrypoint.sh /app/entrypoint.sh

RUN chmod +x /app/entrypoint.sh /app/much-to-do \
  && chown -R app:app /app

USER app

EXPOSE 8080

# Container-level health check against the app's /health endpoint.
HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=5 \
  CMD wget -qO- http://127.0.0.1:8080/health >/dev/null 2>&1 || exit 1

# entrypoint.sh materialises a .env from the container environment (the app
# loads config from a .env file via viper), then execs the binary.
ENTRYPOINT ["/app/entrypoint.sh"]
CMD ["/app/much-to-do"]
