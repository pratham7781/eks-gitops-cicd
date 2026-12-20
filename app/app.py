"""
app.py - The Flask web application for Project 2 (EKS + GitOps).

What this file does (simple words):
- Creates a tiny web server with 3 URLs (called "endpoints"):
    /         -> JSON greeting + version + which pod answered (hostname)
    /health   -> {"status": "ok"}; Docker, Kubernetes probes and the ALB call this
    /version  -> only the version (in EKS this is the short git commit SHA)
- In Docker/Kubernetes it is started by gunicorn (a production web server),
  NOT by "python app.py". The __main__ block at the bottom is only for quick local runs.

Analogy: the app is a shop. /health is the "OPEN" sign on the door. Kubernetes
looks at the sign every few seconds to decide whether to send customers in.
"""

import os
import socket
from datetime import datetime, timezone

from flask import Flask, jsonify

# The message shown on the home page.
# DEMO TIP (Phase 7): change "(v1)" to "(v2)", git push, and watch the pipeline
# build a new image and ArgoCD roll it out automatically.
MESSAGE = "Hello from EKS + GitOps! (v1)"

# APP_VERSION comes from the Docker build (--build-arg) and from the Helm chart
# (set to the image tag = short git SHA). If nothing sets it, we show "local".
APP_VERSION = os.getenv("APP_VERSION", "local")

# gunicorn starts the app with "app:app" = file app.py -> variable called app.
app = Flask(__name__)


@app.get("/")
def index():
    """Home page. hostname = container ID in Docker, pod name in Kubernetes."""
    return jsonify(
        message=MESSAGE,
        version=APP_VERSION,
        hostname=socket.gethostname(),
        time_utc=datetime.now(timezone.utc).isoformat(timespec="seconds"),
    )


@app.get("/health")
def health():
    """Health check: cheap, fast, no database calls. Returns HTTP 200."""
    return jsonify(status="ok"), 200


@app.get("/version")
def version():
    """Shows which version is live - useful to prove a deploy or rollback worked."""
    return jsonify(version=APP_VERSION)


if __name__ == "__main__":
    # Local development only:  python app.py  ->  http://localhost:8080
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
