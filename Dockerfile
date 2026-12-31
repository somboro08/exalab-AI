# syntax=docker/dockerfile:1

# Build Flutter Web from a clean Debian base.
# Avoid prebuilt Flutter images whose file ownership is incompatible with
# Render's rootless BuildKit user-namespace mapping.
FROM debian:bookworm-slim AS build

ENV DEBIAN_FRONTEND=noninteractive \
    FLUTTER_HOME=/opt/flutter \
    PUB_CACHE=/root/.pub-cache \
    TAR_OPTIONS=--no-same-owner \
    PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}"

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates \
      git \
      curl \
      unzip \
      xz-utils \
      zip \
      libglu1-mesa \
    && rm -rf /var/lib/apt/lists/*

# Pin the SDK to the same release used by GitHub Actions.
# TAR_OPTIONS prevents Flutter's downloaded archives from restoring upstream
# UID/GID values that Render's rootless builder cannot represent.
RUN git clone --depth 1 --branch 3.50.4 https://github.com/flutter/flutter.git /opt/flutter \
    && git config --global --add safe.directory /opt/flutter \
    && flutter --version \
    && flutter config --enable-web \
    && flutter precache --web

WORKDIR /app

# Resolve dependencies, including the Google Sign-In platform implementation.
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

COPY . .

# Render exposes configured service environment variables as Docker build args.
# These values are compiled into the Flutter web bundle and are therefore public.
ARG SUPABASE_URL
ARG SUPABASE_ANON_KEY
ARG GOOGLE_WEB_CLIENT_ID

RUN set -eu; \
    test -n "$SUPABASE_URL" || { echo "SUPABASE_URL is required"; exit 1; }; \
    test -n "$SUPABASE_ANON_KEY" || { echo "SUPABASE_ANON_KEY is required"; exit 1; }; \
    printf 'SUPABASE_URL=%s\nSUPABASE_ANON_KEY=%s\n' \
      "$SUPABASE_URL" "$SUPABASE_ANON_KEY" > .env

RUN flutter build web --release --no-tree-shake-icons \
      --dart-define="SUPABASE_URL=$SUPABASE_URL" \
      --dart-define="SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY" \
      --dart-define="GOOGLE_WEB_CLIENT_ID=$GOOGLE_WEB_CLIENT_ID"

# Small production image: only the generated static site and Nginx.
FROM nginx:1.27-alpine AS runtime

COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html

EXPOSE 10000

CMD ["nginx", "-g", "daemon off;"]
