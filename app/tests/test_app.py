"""
test_app.py - Unit tests for the Flask app. Run from the app/ folder with:  pytest -v

What a unit test is (simple words): a small robot that calls our app and checks the
answer is exactly what we expect. If someone breaks /health, a test fails, the CI
pipeline stops, and the broken code never becomes a Docker image.

Flask gives us a "test client" - a fake browser that talks to the app in memory,
so no real server, port or network is needed.
"""

import pytest

from app import app as flask_app


@pytest.fixture
def client():
    """A fixture = setup code pytest runs before each test. Here: a fake browser."""
    flask_app.config["TESTING"] = True
    with flask_app.test_client() as test_client:
        yield test_client


def test_health_returns_200_and_ok(client):
    """The most important test: Kubernetes and the ALB depend on /health."""
    response = client.get("/health")
    assert response.status_code == 200
    assert response.get_json() == {"status": "ok"}


def test_index_returns_expected_fields(client):
    """The home page must always include these keys (the demo relies on them)."""
    response = client.get("/")
    assert response.status_code == 200
    body = response.get_json()
    for field in ("message", "version", "hostname", "time_utc"):
        assert field in body, f"missing field: {field}"


def test_version_endpoint_returns_a_version(client):
    response = client.get("/version")
    assert response.status_code == 200
    assert response.get_json()["version"]


def test_unknown_route_returns_404(client):
    """Sanity check: pages that do not exist must not return 200."""
    assert client.get("/does-not-exist").status_code == 404
