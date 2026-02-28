import sqlite3, json, time, uuid, random

conn = sqlite3.connect('/app/queue.db', isolation_level=None)
conn.execute("CREATE TABLE IF NOT EXISTS logs (id INTEGER PRIMARY KEY, payload TEXT, processed INTEGER DEFAULT 0)")

def insert(payload):
    conn.execute("INSERT INTO logs (payload) VALUES (?)", (json.dumps(payload),))

time.sleep(15)  # Wait for ES boot

# THE TRAP: Inject the "Poison Pill" document that will cause a mapping explosion
poison = {"message": "Matrix payload", "source": "rogue-service", "matrix_data": {}}
for _ in range(30):
    poison["matrix_data"][str(uuid.uuid4())] = random.randint(1, 100)
insert(poison)

# Continuously generate normal traffic
while True:
    normal = {"message": "User login", "status": 200, "user_id": random.randint(1, 1000)}
    insert(normal)
    time.sleep(1)