import time
import uuid
import random
from prometheus_client import start_http_server, Gauge, Counter

API_ERROR_RATE = Counter('api_error_rate_total', 'API error count', ['service', 'code'])

API_SPAN = Gauge('api_span_trace', 'API span trace entry', ['span_id', 'service'])

if __name__ == '__main__':
    start_http_server(8002)
    print("Metrics injector started on port 8002.")
    while True:
        API_ERROR_RATE.labels(service='auth', code='500').inc()
        API_ERROR_RATE.labels(service='auth', code='200').inc()

        API_SPAN.labels(
            span_id=str(uuid.uuid4()),
            service='auth'
        ).set(random.uniform(0, 1))

        time.sleep(0.3)