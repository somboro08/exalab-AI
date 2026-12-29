# syntax=docker/dockerfile:1

# Build Flutter Web with the same SDK version used by CI.
FROM ghcr.io/cirruslabs/flutter:3.35.0 AS build

WORKDIR /app

# Resolve exactly the dependency versions committed in pubspec.lock.
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get --enforce-lockfile

COPY . .

# Render exposes configured service environment variables as Docker build args.
# These values are compiled into the Flutter web bundle and are therefore public.
ARG SUPABASE_URL
ARG SUPABASE_ANON_KEY
ARG GEMINI_API_KEY

RUN set -eu; \
    test -n "$SUPABASE_URL" || { echo "SUPABASE_URL is required"; exit 1; }; \
    test -n "$SUPABASE_ANON_KEY" || { echo "SUPABASE_ANON_KEY is required"; exit 1; }; \
    test -n "$GEMINI_API_KEY" || { echo "GEMINI_API_KEY is required"; exit 1; }

# flutter_dotenv is declared as a Flutter asset, so create it before compiling.
RUN printf 'SUPABASE_URL=%s\nSUPABASE_ANON_KEY=%s\nGEMINI_API_KEY=%s\n' \
      "$SUPABASE_URL" "$SUPABASE_ANON_KEY" "$GEMINI_API_KEY" > .env

RUN flutter config --enable-web && \
    flutter build web --release --no-tree-shake-icons \
      --dart-define="SUPABASE_URL=$SUPABASE_URL" \
      --dart-define="SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY" \
      --dart-define="GEMINI_API_KEY=$GEMINI_API_KEY"

# Small production image: only the generated static site and Nginx.
FROM nginx:1.27-alpine AS runtime

COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html

EXPOSE 10000

CMD ["nginx", "-g", "daemon off;"]
