"""
app.py - the AI DevOps Assistant web app (Flask).

Endpoints:
  GET  /          -> the chat web page (templates/index.html)
  POST /api/ask   -> {"question": "..."} in, {"answer": "..."} out (calls the AI)
  GET  /api/info  -> JSON: message, version, which pod answered, AI mode (used in demos)
  GET  /health    -> {"status": "ok"}  - for Docker, Kubernetes probes and the ALB
  GET  /version   -> the running version (short git SHA in EKS)

Design rules worth explaining in interviews:
  1. /health NEVER calls the AI. If Bedrock is slow, Kubernetes must not think our
     pod is broken and restart it. Health checks test only the app itself.
  2. AI failures never crash the app: they become a friendly HTTP 503 message.
  3. Cost guardrails: max question length, max answer tokens, rate limit per user.
     A public AI endpoint can be spammed, and the spammer's questions are YOUR bill.
"""

import logging
import os
import socket
import threading
import time
from collections import defaultdict, deque
from datetime import datetime, timezone

from flask import Flask, jsonify, render_template, request

from ai_client import AIServiceError, build_assistant_from_env

# DEMO TIP (Phase 8): change "(v1)" to "(v2)", git push, and watch GitOps deploy it.
MESSAGE = "AI DevOps Assistant (v1)"

APP_VERSION = os.getenv("APP_VERSION", "local")
ENVIRONMENT = os.getenv("ENVIRONMENT", "local")
MAX_QUESTION_CHARS = int(os.getenv("AI_MAX_QUESTION_CHARS", "500"))
RATE_LIMIT_PER_MINUTE = int(os.getenv("AI_RATE_LIMIT_PER_MINUTE", "10"))

# Logs go to stdout -> visible in "docker logs" and "kubectl logs".
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")


class RateLimiter:
    """Allows max_requests per window_seconds for each client IP ("sliding window").

    Analogy: a ticket counter that serves each person at most 10 times per minute.
    Honest limitation: the counter lives in memory, so every gunicorn worker in every
    pod counts separately (the real limit is a bit higher). Production would use
    AWS WAF rate rules, API Gateway throttling or a shared Redis counter.
    """

    def __init__(self, max_requests: int, window_seconds: int):
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self._hits = defaultdict(deque)
        self._lock = threading.Lock()  # gunicorn threads share this object

    def allow(self, key: str) -> bool:
        now = time.monotonic()
        with self._lock:
            hits = self._hits[key]
            while hits and now - hits[0] > self.window_seconds:
                hits.popleft()  # forget requests older than the window
            if len(hits) >= self.max_requests:
                return False
            hits.append(now)
            return True


app = Flask(__name__)
assistant = build_assistant_from_env()
rate_limiter = RateLimiter(RATE_LIMIT_PER_MINUTE, 60)


def client_ip() -> str:
    """The real visitor IP. Behind the ALB, request.remote_addr is the ALB itself.
    The ALB APPENDS the real client IP to the END of X-Forwarded-For. Anything
    earlier in that header could be typed in by the user to fake their IP, so we
    trust only the last value."""
    forwarded = request.headers.get("X-Forwarded-For", "")
    if forwarded:
        return forwarded.split(",")[-1].strip()
    return request.remote_addr or "unknown"


@app.get("/")
def index():
    """The chat page. Jinja2 auto-escapes these values (protects against XSS)."""
    return render_template(
        "index.html",
        message=MESSAGE,
        version=APP_VERSION,
        hostname=socket.gethostname(),
        mode=assistant.mode,
        environment=ENVIRONMENT,
    )


@app.get("/api/info")
def info():
    """Machine-readable status. Used by the curl loop in the GitOps demos."""
    return jsonify(
        message=MESSAGE,
        version=APP_VERSION,
        hostname=socket.gethostname(),
        ai_mode=assistant.mode,
        model=assistant.model_id,
        time_utc=datetime.now(timezone.utc).isoformat(timespec="seconds"),
    )


@app.post("/api/ask")
def ask():
    """Validate -> rate-limit -> ask the AI -> return the answer (or a friendly error)."""
    if not rate_limiter.allow(client_ip()):
        return jsonify(error="Too many questions. Please wait a minute and try again."), 429

    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify(error='Send JSON like {"question": "What is a pod?"}'), 400

    question = str(data.get("question", "")).strip()
    if not question:
        return jsonify(error="Please type a question."), 400
    if len(question) > MAX_QUESTION_CHARS:
        return jsonify(error=f"Question too long (max {MAX_QUESTION_CHARS} characters)."), 400

    try:
        result = assistant.ask(question)
    except AIServiceError:
        return jsonify(error="The AI service is temporarily unavailable. Please try again."), 503

    return jsonify(
        answer=result["answer"],
        usage=result["usage"],
        mode=assistant.mode,
        model=assistant.model_id,
        hostname=socket.gethostname(),
    )


@app.get("/health")
def health():
    """Cheap and fast. Deliberately does NOT call Bedrock (see design rule 1)."""
    return jsonify(status="ok"), 200


@app.get("/version")
def version():
    return jsonify(version=APP_VERSION)


if __name__ == "__main__":
    # Local development only:  python app.py  ->  http://localhost:8080
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
