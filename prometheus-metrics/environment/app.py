import time
import uuid
import random
from prometheus_client import start_http_server, Counter, Gauge, Histogram

HTTP_REQUESTS = Counter('http_requests_total', 'Total HTTP Requests', ['method', 'endpoint'])
HTTP_LATENCY  = Histogram('http_request_duration_seconds', 'Request latency', ['endpoint'])
USER_SESSION = Gauge('user_session_active', 'Active user sessions', ['user_id'])
QUERY_TRACE = Gauge('db_query_trace', 'Database query trace', ['trace_id', 'db_host'])

if __name__ == '__main__':
    start_http_server(8000)
    print("Application started on port 8000.")
    while True:
        HTTP_REQUESTS.labels(method='GET', endpoint='/api/v1/data').inc()
        HTTP_LATENCY.labels(endpoint='/api/v1/data').observe(random.uniform(0.01, 0.5))

        QUERY_TRACE.labels(
            trace_id=str(uuid.uuid4()),
            db_host='db.internal'
        ).set(random.uniform(0, 50))

        QUERY_TRACE.labels(
            trace_id='',
            db_host='cache.internal'
        ).set(random.uniform(0, 20))

        USER_SESSION.labels(user_id=str(uuid.uuid4())).set(random.randint(1, 100))

        time.sleep(0.5)