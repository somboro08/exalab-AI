# ============================================================
# Dockerfile – Flutter Web for Render / any container host
# ============================================================
# Stage 1: Build
FROM ghcr.io/cirruslabs/flutter:3.24.5 AS build

WORKDIR /app

# Copy dependency files first (better cache)
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

# Copy the rest of the source
COPY . .

# Build arguments (passed at build time from Render)
ARG SUPABASE_URL
ARG SUPABASE_ANON_KEY
ARG GEMINI_API_KEY

# Create .env so flutter_dotenv can read it if needed
RUN echo "SUPABASE_URL=$SUPABASE_URL" > .env && \
    echo "SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY" >> .env && \
    echo "GEMINI_API_KEY=$GEMINI_API_KEY" >> .env

# Build web release
RUN flutter config --enable-web && \
    flutter build web --release \
      --dart-define=SUPABASE_URL=$SUPABASE_URL \
      --dart-define=SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY \
      --dart-define=GEMINI_API_KEY=$GEMINI_API_KEY

# ============================================================
# Stage 2: Serve with nginx
FROM nginx:1.27-alpine

# Copy built web files
COPY --from=build /app/build/web /usr/share/nginx/html

# Simple nginx config for SPA (Flutter web)
RUN echo 'server { \
    listen 80; \
    server_name _; \
    root /usr/share/nginx/html; \
    index index.html; \
    location / { \
        try_files $uri $uri/ /index.html; \
    } \
    # Cache static assets \
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2)$ { \
        expires 1y; \
        add_header Cache-Control "public, immutable"; \
    } \
}' > /etc/nginx/conf.d/default.conf

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
