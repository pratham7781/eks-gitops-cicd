# syntax=docker/dockerfile:1
# =============================================================================
# Dockerfile - builds the container image for the Flask app.
#
# MULTI-STAGE BUILD (simple words): we use two "rooms".
#   Stage 1 "builder" = the messy workshop where we install Python packages.
#   Stage 2 "runtime" = the clean showroom. We carry over ONLY the finished
#                       packages + our code. Build leftovers stay behind.
# Result: a smaller image with fewer things an attacker could abuse.
# =============================================================================

# ---------- Stage 1: builder ----------
# python:3.12-slim = official Python on a minimal Debian. Both stages MUST use the
# same base so the virtual environment we copy works in the second stage.
FROM python:3.12-slim AS builder

# No pip cache inside the image, no "new pip version" nag messages.
ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build

# A virtual environment = one folder (/opt/venv) holding all our packages.
# Easy to copy to the next stage as a single unit.
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Copy ONLY requirements first. Docker caches each step ("layer"), so if
# requirements.txt did not change, this slow pip step is reused on the next build.
COPY requirements.txt .
RUN pip install --upgrade pip && pip install -r requirements.txt

# ---------- Stage 2: runtime ----------
FROM python:3.12-slim AS runtime

# APP_VERSION is passed by CI with --build-arg (the git SHA). Default: "local".
ARG APP_VERSION=local

# PYTHONDONTWRITEBYTECODE: do not write .pyc files (filesystem is read-only in K8s)
# PYTHONUNBUFFERED: print logs immediately so "docker logs"/"kubectl logs" show them
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    APP_VERSION=${APP_VERSION}

# Create a normal (non-root) user with a fixed numeric ID 10001.
# Analogy: the app gets a visitor badge, not the master key. If it is hacked,
# the attacker is NOT root inside the container.
RUN groupadd --system --gid 10001 appgroup \
 && useradd --system --uid 10001 --gid appgroup --no-create-home \
    --shell /usr/sbin/nologin appuser

WORKDIR /app

# Bring over only the finished packages from the builder stage...
COPY --from=builder /opt/venv /opt/venv
# ...and only our application code (tests, docs etc. are NOT copied).
COPY --chown=appuser:appgroup app.py .

# Switch to the non-root user. Numeric form (10001) lets Kubernetes
# "runAsNonRoot: true" verify it is not root.
USER 10001:10001

# Documentation only: the app listens on 8080 (ports < 1024 need root).
EXPOSE 8080

# Docker-level health check (Kubernetes ignores this and uses its own probes).
# slim images have no curl, so we use Python's built-in urllib.
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2).status == 200 else 1)"

# gunicorn = production web server (Flask's built-in server is for development only).
#   --workers 2 --threads 2   : handle several requests at the same time
#   --worker-tmp-dir /dev/shm : write heartbeat files to memory (root FS is read-only in K8s)
#   --access-logfile -        : send access logs to stdout so we can see requests
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--threads", "2", \
     "--worker-tmp-dir", "/dev/shm", "--access-logfile", "-", "app:app"]
