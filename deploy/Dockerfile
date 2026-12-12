# syntax=docker/dockerfile:1
FROM --platform=$BUILDPLATFORM debian:bookworm-slim AS build
ARG FLUTTER_VERSION=3.50.1
ENV PATH="/opt/flutter/bin:${PATH}"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl git libglu1-mesa unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --single-branch --depth 1 --branch "$FLUTTER_VERSION" \
    https://github.com/flutter/flutter.git /opt/flutter

WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
RUN flutter --suppress-analytics pub get --enforce-lockfile
COPY lib/ lib/
COPY web/ web/
RUN flutter --suppress-analytics build web --release --no-pub \
    --base-href /console/ --no-web-resources-cdn --no-wasm-dry-run \
    --dart-define=ESKETIT_API_BASE_URL=/api/ --dart-define=SENTRY_DSN=

FROM busybox:1.37.0
LABEL org.opencontainers.image.source="https://github.com/mishkov/esketit_music_console"
COPY --from=build /src/build/web/ /console/
