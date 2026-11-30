"""SpotWise demo worker: pulls jobs from the Storage Queue, 'processes' them, deletes them.

If a pod is evicted mid-job (Spot), the message becomes visible again after
VISIBILITY_TIMEOUT and another worker picks it up (at-least-once delivery).
"""
import os
import signal
import time

from azure.identity import DefaultAzureCredential
from azure.storage.queue import QueueClient

STORAGE_ACCOUNT = os.environ["STORAGE_ACCOUNT"]
QUEUE_NAME = os.environ.get("QUEUE_NAME", "jobs")
JOB_SECONDS = float(os.environ.get("JOB_SECONDS", "5"))
VISIBILITY_TIMEOUT = int(os.environ.get("VISIBILITY_TIMEOUT", "30"))

running = True


def stop(*_):
    global running
    running = False


signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)


def main():
    q = QueueClient(
        account_url=f"https://{STORAGE_ACCOUNT}.queue.core.windows.net",
        queue_name=QUEUE_NAME,
        credential=DefaultAzureCredential(),
    )
    print(f"worker started, queue={QUEUE_NAME}", flush=True)
    while running:
        got = False
        for msg in q.receive_messages(max_messages=1, visibility_timeout=VISIBILITY_TIMEOUT):
            got = True
            time.sleep(JOB_SECONDS)  # simulated work
            q.delete_message(msg)
            print(f"done {msg.id}", flush=True)
        if not got:
            time.sleep(1)
    print("worker stopping", flush=True)


if __name__ == "__main__":
    main()
