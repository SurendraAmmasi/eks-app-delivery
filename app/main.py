"""pulse-api: a small FastAPI service built to be observed.

Exposes business endpoints plus health probes and Prometheus metrics,
so the platform around it (CI/CD, Kubernetes, monitoring) has something
real to deploy, scale and alert on.
"""

import asyncio
import os
import random
import time

from fastapi import FastAPI, HTTPException, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest
from pydantic import BaseModel

APP_VERSION = os.getenv("APP_VERSION", "dev")

REQUESTS = Counter(
    "http_requests_total",
    "Total HTTP requests",
    ["method", "path", "status"],
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
    buckets=(0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5),
)
IN_FLIGHT = Gauge("http_requests_in_flight", "Requests currently being served")
BUILD_INFO = Gauge("app_build_info", "Build information", ["version"])
BUILD_INFO.labels(version=APP_VERSION).set(1)

app = FastAPI(title="pulse-api", version=APP_VERSION)

_ready = {"value": True}
_items: dict[int, dict] = {}
_next_id = {"value": 1}


class Item(BaseModel):
    name: str
    price: float


@app.middleware("http")
async def metrics_middleware(request: Request, call_next):
    # Use the route template (/api/items/{item_id}) not the raw path,
    # so metric cardinality stays bounded.
    if request.url.path == "/metrics":
        return await call_next(request)
    IN_FLIGHT.inc()
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        route = request.scope.get("route")
        path = getattr(route, "path", "unmatched")
        LATENCY.labels(request.method, path).observe(time.perf_counter() - start)
        REQUESTS.labels(request.method, path, str(status)).inc()
        IN_FLIGHT.dec()


@app.get("/")
def root():
    return {"service": "pulse-api", "version": APP_VERSION}


@app.get("/healthz")
def healthz():
    """Liveness: the process is up."""
    return {"status": "ok"}


@app.get("/readyz")
def readyz(response: Response):
    """Readiness: the pod should receive traffic."""
    if not _ready["value"]:
        response.status_code = 503
        return {"status": "not ready"}
    return {"status": "ready"}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.get("/api/items")
def list_items():
    return list(_items.values())


@app.post("/api/items", status_code=201)
def create_item(item: Item):
    # A monotonic counter, not len(_items) + 1: after a delete, len() would
    # hand out an ID that is still in use and overwrite that item.
    item_id = _next_id["value"]
    _next_id["value"] += 1
    _items[item_id] = {"id": item_id, **item.model_dump()}
    return _items[item_id]


@app.get("/api/items/{item_id}")
def get_item(item_id: int):
    if item_id not in _items:
        raise HTTPException(status_code=404, detail="item not found")
    return _items[item_id]


@app.delete("/api/items/{item_id}", status_code=204)
def delete_item(item_id: int):
    if _items.pop(item_id, None) is None:
        raise HTTPException(status_code=404, detail="item not found")
    return Response(status_code=204)


# --- Chaos endpoints: used to demo alerts and dashboards -------------------


@app.get("/chaos/slow")
async def chaos_slow(seconds: float = 1.0):
    """Respond slowly, to push p95 latency over the alert threshold."""
    await asyncio.sleep(min(seconds, 5.0))
    return {"slept": seconds}


@app.get("/chaos/error")
def chaos_error(rate: float = 1.0):
    """Fail a share of requests, to trigger the error-rate alert."""
    if random.random() < rate:
        raise HTTPException(status_code=500, detail="injected failure")
    return {"status": "lucky"}
