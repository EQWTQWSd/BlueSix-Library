FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    YT_CLOUD=1 \
    PORT=7860 \
    CACHE_DIR=/tmp/bluesix_yt_cache \
    WEB_CACHE_DIR=/tmp/bluesix_web \
    PATH="/usr/local/bin:${PATH}"

RUN apt-get update && apt-get install -y --no-install-recommends \
    ffmpeg \
    ca-certificates \
    curl \
    unzip \
    chromium \
    fonts-tlwg-garuda \
    fonts-dejavu-core \
    && rm -rf /var/lib/apt/lists/* \
    && curl -fsSL https://deno.land/install.sh | DENO_INSTALL=/usr/local sh \
    && deno --version \
    && pip install --no-cache-dir -U "yt-dlp[default,curl-cffi]"

RUN useradd -m -u 1000 appuser \
    && mkdir -p /app /tmp/bluesix_yt_cache /tmp/bluesix_web \
    && chown -R appuser:appuser /app /tmp/bluesix_yt_cache /tmp/bluesix_web

WORKDIR /app
COPY --chown=appuser:appuser BlueSix_YT_Bridge.py /app/BlueSix_YT_Bridge.py
COPY --chown=appuser:appuser yt_ad_guard_core.js /app/yt_ad_guard_core.js

USER appuser
EXPOSE 7860

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import os,urllib.request; urllib.request.urlopen(f'http://127.0.0.1:{os.environ.get(\"PORT\",\"7860\")}/health', timeout=3)"

CMD ["python", "/app/BlueSix_YT_Bridge.py", "--cloud"]
