"""
test_app.py - unit tests for the web endpoints. Run from app/ with:  pytest -v

These tests NEVER call AWS. The fixture below swaps the real AI for MockAssistant,
and some tests swap in a "FailingAssistant" to prove the app handles AI outages.
Swapping a real dependency for a fake one is called MOCKING - like a fire drill
with a pretend fire: you test the reaction without the real (costly) thing.
"""

import pytest

import app as app_module
from ai_client import AIServiceError, MockAssistant


class FailingAssistant:
    """A fake AI that is always broken - simulates Bedrock being down."""

    mode = "bedrock"
    model_id = "fake-model"

    def ask(self, question):
        raise AIServiceError("simulated outage")


@pytest.fixture
def client(monkeypatch):
    """Fresh fake browser for each test, with mock AI and a generous rate limit."""
    monkeypatch.setattr(app_module, "assistant", MockAssistant())
    monkeypatch.setattr(app_module, "rate_limiter", app_module.RateLimiter(100, 60))
    app_module.app.config["TESTING"] = True
    with app_module.app.test_client() as test_client:
        yield test_client


# ---------- basic endpoints ----------

def test_health_returns_200_and_ok(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json() == {"status": "ok"}


def test_index_returns_chat_page(client):
    response = client.get("/")
    assert response.status_code == 200
    assert response.content_type.startswith("text/html")
    assert b"AI DevOps Assistant" in response.data


def test_info_returns_expected_fields(client):
    body = client.get("/api/info").get_json()
    for field in ("message", "version", "hostname", "ai_mode", "model", "time_utc"):
        assert field in body, f"missing field: {field}"


def test_version_endpoint_returns_a_version(client):
    assert client.get("/version").get_json()["version"]


def test_unknown_route_returns_404(client):
    assert client.get("/does-not-exist").status_code == 404


# ---------- /api/ask: happy path + input validation ----------

def test_ask_returns_answer_in_mock_mode(client):
    response = client.post("/api/ask", json={"question": "What is a pod?"})
    assert response.status_code == 200
    body = response.get_json()
    assert "What is a pod?" in body["answer"]
    assert body["mode"] == "mock"


def test_ask_rejects_empty_question(client):
    assert client.post("/api/ask", json={"question": "   "}).status_code == 400


def test_ask_rejects_too_long_question(client):
    long_question = "x" * (app_module.MAX_QUESTION_CHARS + 1)
    assert client.post("/api/ask", json={"question": long_question}).status_code == 400


def test_ask_rejects_non_json_body(client):
    response = client.post("/api/ask", data="hello", content_type="text/plain")
    assert response.status_code == 400


# ---------- /api/ask: failure handling + guardrails ----------

def test_ask_returns_503_when_ai_is_down(client, monkeypatch):
    monkeypatch.setattr(app_module, "assistant", FailingAssistant())
    response = client.post("/api/ask", json={"question": "What is a pod?"})
    assert response.status_code == 503
    assert "unavailable" in response.get_json()["error"]


def test_health_still_ok_when_ai_is_down(client, monkeypatch):
    """Design rule 1: an AI outage must NOT make Kubernetes restart our pods."""
    monkeypatch.setattr(app_module, "assistant", FailingAssistant())
    assert client.get("/health").status_code == 200


def test_ask_is_rate_limited(client, monkeypatch):
    monkeypatch.setattr(app_module, "rate_limiter", app_module.RateLimiter(2, 60))
    for _ in range(2):
        assert client.post("/api/ask", json={"question": "hi"}).status_code == 200
    assert client.post("/api/ask", json={"question": "hi"}).status_code == 429


def test_rate_limit_ignores_spoofed_forwarded_ips(client, monkeypatch):
    """Only the LAST X-Forwarded-For value (added by the ALB) counts as the client."""
    monkeypatch.setattr(app_module, "rate_limiter", app_module.RateLimiter(1, 60))
    first = client.post("/api/ask", json={"question": "hi"},
                        headers={"X-Forwarded-For": "1.1.1.1, 10.0.0.5"})
    faked = client.post("/api/ask", json={"question": "hi"},
                        headers={"X-Forwarded-For": "9.9.9.9, 10.0.0.5"})
    other = client.post("/api/ask", json={"question": "hi"},
                        headers={"X-Forwarded-For": "10.0.0.6"})
    assert first.status_code == 200
    assert faked.status_code == 429  # changing the fake first IP does not help
    assert other.status_code == 200  # a genuinely different client is allowed
