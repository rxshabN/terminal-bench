import os
import random
import json
import struct

SHARDS_PIPE = list(range(5))       
SHARDS_TAB  = list(range(5, 9))    
DATES_OLD   = ["2026-02-08", "2026-02-18"]
DATE_RECENT = "2026-02-23"
BASE_DIR    = "/var/log/app"

ACTIONS  = ["LOGIN", "QUERY", "UPDATE", "DELETE", "UPLOAD"]
STATUSES = ["200", "400", "403", "500", "503"]


def shard_dir(shard):
    if shard == 8:
        return os.path.join(BASE_DIR, "archive", "shard_8")
    return os.path.join(BASE_DIR, f"shard_{shard}")


def write_shard(shard, date, lines_target=300000):
    sep = "\t" if shard in SHARDS_TAB else "|"
    d = shard_dir(shard)
    os.makedirs(d, exist_ok=True)
    path = os.path.join(d, f"server-{date}.log")

    non_monotonic = shard in (6, 7) and date in DATES_OLD

    base_ts = {
        "2026-02-08": 1769500000000,
        "2026-02-18": 1770400000000,
        "2026-02-23": 1770900000000,
    }[date]

    lines_written = 0
    buffer = [] if non_monotonic else None

    def make_line(ts, req_id, user_id, action, status):
        latency = random.randint(10, 500)
        msg = "Transaction processed with standard telemetry constraints."
        return sep.join([str(ts), req_id, user_id, action, status, str(latency), msg]) + "\n"

    with open(path, "w") as f:
        while lines_written < lines_target:
            burst = random.randint(1, 10)
            req_id = f"req_{random.randint(1000, 9999)}"
            user_id = f"usr_{random.randint(100, 999)}"
            action = random.choice(ACTIONS)
            status = random.choice(STATUSES)

            for _ in range(burst):
                ts = base_ts + lines_written * 10
                line = make_line(ts, req_id, user_id, action, status)

                if non_monotonic:
                    buffer.append(line)
                else:
                    if shard == 3 and date in DATES_OLD and lines_written % 150 == 0:
                        corruption_type = lines_written % 3
                        if corruption_type == 0:
                            f.write(f"{ts}|req_CORRUPT\n")           
                        elif corruption_type == 1:
                            f.write("GARBAGE\xff\xfe\xfd_NO_FIELDS\n")  
                        else:
                            f.write(f"NOTANUMBER|x|y|z|w|v|msg\n")   

                    f.write(line)
                lines_written += 1

        if non_monotonic:
            block = 5000
            chunks = [buffer[i:i+block] for i in range(0, len(buffer), block)]
            random.shuffle(chunks)
            for chunk in chunks:
                random.shuffle(chunk)
                for line in chunk:
                    f.write(line)


def write_recent(shard, date):
    sep = "\t" if shard in SHARDS_TAB else "|"
    d = shard_dir(shard)
    os.makedirs(d, exist_ok=True)
    path = os.path.join(d, f"server-{date}.log")
    base_ts = 1770900000000
    with open(path, "w") as f:
        for i in range(50000):
            ts = base_ts + i * 10
            req_id = f"req_{random.randint(1000, 9999)}"
            user_id = f"usr_{random.randint(100, 999)}"
            action = random.choice(ACTIONS)
            status = random.choice(STATUSES)
            latency = random.randint(10, 500)
            msg = "Recent transaction."
            line = sep.join([str(ts), req_id, user_id, action, status, str(latency), msg]) + "\n"
            f.write(line)


def build_manifest():
    shards = []
    for s in range(9):
        shards.append({
            "shard_id": s,
            "path": shard_dir(s),
            "delimiter": "tab" if s in SHARDS_TAB else "pipe",
            "dates_to_compact": DATES_OLD,
        })
    manifest = {
        "description": "Log shard manifest. ALL shards must be compacted.",
        "shards": shards,
    }
    with open(os.path.join(BASE_DIR, "MANIFEST.json"), "w") as f:
        json.dump(manifest, f, indent=2)


if __name__ == "__main__":
    os.makedirs(BASE_DIR, exist_ok=True)

    all_shards = SHARDS_PIPE + SHARDS_TAB

    print("Generating old log shards...")
    for shard in all_shards:
        for date in DATES_OLD:
            print(f"  shard_{shard} / {date}")
            write_shard(shard, date)

    print("Generating recent log shards...")
    for shard in all_shards:
        write_recent(shard, DATE_RECENT)

    print("Writing MANIFEST.json...")
    build_manifest()
    print("Done.")