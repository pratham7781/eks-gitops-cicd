# syntax=docker/dockerfile:1
# =============================================================================
# Dockerfile - builds the container image for the AI DevOps Assistant.
#
# MULTI-STAGE BUILD (simple words): two "rooms".
#   Stage 1 "builder" = the messy workshop where Python packages are installed.
#   Stage 2 "runtime" = the clean showroom. Only finished packages + our code
#                       are carried over. Build leftovers stay behind.
# =============================================================================

# ---------- Stage 1: builder ----------
# Both stages MUST use the same base so the copied virtual environment works.
FROM python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build

# A virtual environment = one folder (/opt/venv) holding all our packages,
# easy to copy to the next stage as a single unit.
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Copy ONLY requirements first: if they did not change, Docker reuses this
# cached layer and skips the slow pip install on the next build.
COPY requirements.txt .
RUN pip install --upgrade pip && pip install -r requirements.txt

# ---------- Stage 2: runtime ----------
FROM python:3.12-slim AS runtime

# APP_VERSION is passed by CI with --build-arg (the git SHA). Default: "local".
ARG APP_VERSION=local

# PYTHONDONTWRITEBYTECODE: no .pyc files (filesystem is read-only in Kubernetes)
# PYTHONUNBUFFERED: print logs immediately so "docker logs"/"kubectl logs" show them
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    APP_VERSION=${APP_VERSION}

# Non-root user with a fixed numeric ID 10001 (a visitor badge, not the master key).
RUN groupadd --system --gid 10001 appgroup \
 && useradd --system --uid 10001 --gid appgroup --no-create-home \
    --shell /usr/sbin/nologin appuser

WORKDIR /app

# Only the finished packages from the builder stage...
COPY --from=builder /opt/venv /opt/venv
# ...and only our application code + the chat page template (no tests, no docs).
COPY --chown=appuser:appgroup app.py ai_client.py ./
COPY --chown=appuser:appgroup templates ./templates

# Numeric user so Kubernetes "runAsNonRoot: true" can verify it is not root.
USER 10001:10001

EXPOSE 8080

# Docker-level health check (Kubernetes ignores this and uses its own probes).
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2).status == 200 else 1)"

# gunicorn = production web server.
#   --workers 2 --threads 2   : up to 4 requests at the same time per container
#   --timeout 60              : an AI answer can take several seconds; give it room
#   --worker-tmp-dir /dev/shm : heartbeat files in memory (root FS is read-only in K8s)
#   --access-logfile -        : access logs to stdout
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--threads", "2", \
     "--timeout", "60", "--worker-tmp-dir", "/dev/shm", "--access-logfile", "-", "app:app"]
