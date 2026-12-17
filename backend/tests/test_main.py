import importlib

from fastapi.testclient import TestClient


def client(monkeypatch, **env) -> TestClient:
    for k, v in env.items():
        monkeypatch.setenv(k, v)
    import app.main

    return TestClient(importlib.reload(app.main).app)


def test_health(monkeypatch):
    r = client(monkeypatch).get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_hello(monkeypatch):
    r = client(monkeypatch, APP_VERSION="abc123").get("/api/hello", params={"name": "Ann"})
    assert r.json() == {"message": "Hello, Ann!", "version": "abc123"}


def test_cors_allows_configured_origin(monkeypatch):
    c = client(
        monkeypatch,
        CORS_ALLOW_ORIGINS="https://muffin.example.com",
        CORS_ALLOW_ORIGIN_REGEX=r"https://plain-muffin\.[a-z0-9-]+\.workers\.dev",
    )
    ok = c.get("/api/hello", headers={"Origin": "https://muffin.example.com"})
    assert ok.headers["access-control-allow-origin"] == "https://muffin.example.com"
    dev = c.get("/api/hello", headers={"Origin": "https://plain-muffin.acme.workers.dev"})
    assert dev.headers["access-control-allow-origin"] == "https://plain-muffin.acme.workers.dev"
    bad = c.get("/api/hello", headers={"Origin": "https://evil.example.com"})
    assert "access-control-allow-origin" not in bad.headers
