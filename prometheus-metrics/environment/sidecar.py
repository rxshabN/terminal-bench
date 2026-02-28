import time
import uuid
import random
from prometheus_client import start_http_server, Gauge, Counter

CACHE_HIT_RATIO = Gauge('cache_hit_ratio', 'Cache hit ratio by region', ['region'])

EVENT_STREAM = Gauge('event_stream_record', 'Event stream entry', ['event_id', 'pipeline'])

if __name__ == '__main__':
    start_http_server(8001)
    print("Sidecar started on port 8001.")
    while True:
        CACHE_HIT_RATIO.labels(region='us-east').set(random.uniform(0.7, 0.99))
        CACHE_HIT_RATIO.labels(region='eu-west').set(random.uniform(0.6, 0.95))
        EVENT_STREAM.labels(
            event_id=str(uuid.uuid4()),
            pipeline='ingest-v2'
        ).set(random.uniform(0, 1))
        time.sleep(0.5)