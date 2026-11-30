"""SpotWise demo API.

GET  /healthz        liveness/readiness
GET  /cpu?ms=100     burn CPU for ~ms milliseconds (simulates request work)
POST /jobs?n=1       enqueue n jobs on the Azure Storage Queue
GET  /metrics        Prometheus metrics (http_requests_total drives KEDA)
"""
import json
import os
import time
import uuid

from azure.identity import DefaultAzureCredential
from azure.storage.queue import QueueClient
from fastapi import FastAPI, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, generate_latest

STORAGE_ACCOUNT = os.environ.get("STORAGE_ACCOUNT", "")
QUEUE_NAME = os.environ.get("QUEUE_NAME", "jobs")

app = FastAPI(title="spotwise-api")
REQUESTS = Counter("http_requests", "HTTP requests", ["path", "method", "status"])

_queue: QueueClient | None = None


def queue() -> QueueClient:
    global _queue
    if _queue is None:
        _queue = QueueClient(
            account_url=f"https://{STORAGE_ACCOUNT}.queue.core.windows.net",
            queue_name=QUEUE_NAME,
            credential=DefaultAzureCredential(),
        )
    return _queue


@app.middleware("http")
async def count_requests(request: Request, call_next):
    response = await call_next(request)
    if request.url.path not in ("/metrics", "/healthz"):
        REQUESTS.labels(request.url.path, request.method, response.status_code).inc()
    return response


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.get("/cpu")
def cpu(ms: int = 100):
    ms = max(1, min(ms, 2000))
    end = time.perf_counter() + ms / 1000
    x = 0
    while time.perf_counter() < end:
        x += 1
    return {"burned_ms": ms}


@app.post("/jobs")
def enqueue(n: int = 1):
    n = max(1, min(n, 100))
    q = queue()
    for _ in range(n):
        q.send_message(json.dumps({"id": str(uuid.uuid4()), "ts": time.time()}))
    return {"enqueued": n}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
