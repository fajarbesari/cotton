# syntax=docker/dockerfile:1

# --- Build stage ---
FROM dart:stable AS build
WORKDIR /app

# Install dependencies first (better layer cache).
COPY pubspec.* ./
RUN dart pub get

# Copy source and build a self-contained executable.
COPY . .
RUN dart pub get --offline && \
    dart compile exe bin/server.dart -o /app/bin/server

# --- Runtime stage ---
FROM debian:bookworm-slim AS runtime
RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates libsqlite3-0 sqlite3 wget && \
    rm -rf /var/lib/apt/lists/* && \
    ln -s "$(find /usr/lib -name libsqlite3.so.0 | head -n1)" /usr/lib/libsqlite3.so && \
    groupadd --system --gid 10001 cotton && \
    useradd --system --uid 10001 --gid cotton --home /app --shell /usr/sbin/nologin cotton && \
    mkdir -p /app /data /backups && \
    chown -R cotton:cotton /app /data /backups

WORKDIR /app
COPY --from=build /app/bin/server /app/server

# Default to a persistent data path inside the container; override via DB_PATH.
ENV APP_ENV=production \
    PORT=3000 \
    DB_PATH=/data/cotton_backend.db \
    LOG_FORMAT=json

# The Android app that is released with this image. Apps ask for it to offer an
# update; empty means there is none.
ARG ANDROID_APP_VERSION=""
ARG ANDROID_APP_BUILD=""
ENV ANDROID_APP_VERSION=${ANDROID_APP_VERSION} \
    ANDROID_APP_BUILD=${ANDROID_APP_BUILD}

EXPOSE 3000
USER cotton:cotton
VOLUME ["/data"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:${PORT}/health >/dev/null || exit 1

ENTRYPOINT ["/app/server"]
