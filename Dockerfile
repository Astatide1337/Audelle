# syntax=docker/dockerfile:1.7
# Static assets are the same on every architecture, so build them natively.
FROM --platform=$BUILDPLATFORM node:24-alpine@sha256:7d55d6023106f9c90ddf946e98fcbc979b53c2f5141e7b5b9fd3d115330e832a AS web-build
WORKDIR /src/web
COPY web/package.json web/package-lock.json ./
RUN npm ci --ignore-scripts
COPY web/ ./
RUN npm run build

FROM ghcr.io/astral-sh/uv:0.13.4@sha256:9f130421e930bfbdc563c00740466603f8723158e90297d07957c2294640262b AS uv

# yt-dlp uses a JavaScript runtime to solve YouTube's current player
# challenges. Without it, URLs may resolve but downloads are throttled enough
# to time out in the browser.
FROM denoland/deno:bin-2.5.1@sha256:49ba8ba927b71c772b4f244206dc1045d35f41d502e13c6f7a053e09821a58ab AS deno

FROM python:3.11-slim-bookworm@sha256:ef56ae98435cc40d8a27020b0b32a9941515acd5840f0fba34858bb34dd362d1 AS python-build
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    FASTEMBED_CACHE_PATH=/opt/fastembed-cache
WORKDIR /app/server
COPY server/pyproject.toml server/uv.lock ./
RUN uv sync --frozen --no-dev
COPY server/app ./app
RUN uv run python -c "from app.mood_parser.embedder import warm_up; warm_up()"

FROM python:3.11-slim-bookworm@sha256:ef56ae98435cc40d8a27020b0b32a9941515acd5840f0fba34858bb34dd362d1 AS runtime
ENV PATH=/app/server/.venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    HOME=/tmp \
    XDG_CACHE_HOME=/tmp/.cache \
    FASTEMBED_CACHE_PATH=/opt/fastembed-cache \
    AUDELLE_WEB_DIST=/app/web
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends ffmpeg \
    && ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libmp3lame \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 audelle \
    && useradd --uid 10001 --gid 10001 --no-create-home --home-dir /tmp audelle
WORKDIR /app/server
COPY --from=deno /deno /usr/local/bin/deno
COPY --from=python-build --chown=10001:10001 /app/server/.venv ./.venv
COPY --from=python-build --chown=10001:10001 /app/server/app ./app
COPY --from=python-build --chown=10001:10001 /opt/fastembed-cache /opt/fastembed-cache
COPY --from=web-build --chown=10001:10001 /src/web/dist /app/web
USER 10001:10001
EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--forwarded-allow-ips=*", "--no-server-header"]
