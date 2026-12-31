# syntax=docker/dockerfile:1

# Build Flutter Web with the same SDK version used by CI.
# Use the web-only image to avoid carrying Android tooling into Render's build.
FROM plugfox/flutter:3.50.4-web AS build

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

RUN flutter config --enable-web && \
    flutter build web --release --no-tree-shake-icons \
      --dart-define="SUPABASE_URL=$SUPABASE_URL" \
      --dart-define="SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY" \
      --dart-define="GOOGLE_WEB_CLIENT_ID=$GOOGLE_WEB_CLIENT_ID"

# Small production image: only the generated static site and Nginx.
FROM nginx:1.27-alpine AS runtime

COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html

EXPOSE 10000

CMD ["nginx", "-g", "daemon off;"]
