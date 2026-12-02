from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_root_reports_service_name():
    r = client.get("/")
    assert r.status_code == 200
    assert r.json()["service"] == "pulse-api"


def test_health_and_ready_probes():
    assert client.get("/healthz").status_code == 200
    assert client.get("/readyz").status_code == 200


def test_create_and_get_item():
    created = client.post("/api/items", json={"name": "coffee", "price": 3.5})
    assert created.status_code == 201
    item_id = created.json()["id"]
    fetched = client.get(f"/api/items/{item_id}")
    assert fetched.json()["name"] == "coffee"


def test_missing_item_returns_404():
    assert client.get("/api/items/99999").status_code == 404


def test_delete_item():
    item_id = client.post("/api/items", json={"name": "tea", "price": 2.0}).json()["id"]
    assert client.delete(f"/api/items/{item_id}").status_code == 204
    assert client.get(f"/api/items/{item_id}").status_code == 404
    assert client.delete(f"/api/items/{item_id}").status_code == 404


def test_ids_not_reused_after_delete():
    first = client.post("/api/items", json={"name": "a", "price": 1}).json()["id"]
    second = client.post("/api/items", json={"name": "b", "price": 1}).json()["id"]
    client.delete(f"/api/items/{first}")
    third = client.post("/api/items", json={"name": "c", "price": 1}).json()["id"]
    assert third not in (first, second)
    assert client.get(f"/api/items/{second}").json()["name"] == "b"


def test_metrics_use_route_template_not_raw_path():
    client.get("/api/items/12345")
    body = client.get("/metrics").text
    assert "http_requests_total" in body
    assert 'path="/api/items/{item_id}"' in body
    assert 'path="/api/items/12345"' not in body


def test_chaos_error_always_fails_at_rate_one():
    assert client.get("/chaos/error?rate=1").status_code == 500
