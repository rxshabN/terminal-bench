import os
import struct
import zlib
import json

BASE = "/var/log/app"


def process_shard(shard_info):
    d = shard_info["path"]
    sep = "\t" if shard_info["delimiter"] == "tab" else "|"
    dates = shard_info["dates_to_compact"]

    for date in dates:
        in_path = None
        for fname in os.listdir(d):
            if date in fname and fname.endswith(".log"):
                in_path = os.path.join(d, fname)
                break
        if not in_path:
            continue

        temp_log = in_path + ".tmp"
        idx_path = in_path + ".idx"

        seen = set()
        
        output_lines = []   
        byte_offset = 0

        with open(in_path, "rb") as f_in:
            for raw_line in f_in:
                try:
                    line = raw_line.decode("utf-8")
                except UnicodeDecodeError:
                    continue  

                parts = line.split(sep)

                if len(parts) < 7:
                    continue
                if not parts[0].strip().isdigit():
                    continue

                sig = f"{parts[1]}|{parts[2]}|{parts[3]}|{parts[4]}"
                if sig in seen:
                    continue
                seen.add(sig)

                output_lines.append((int(parts[0].strip()), raw_line, byte_offset))
                byte_offset += len(raw_line)

        with open(temp_log, "wb") as f_out:
            for _, raw_line, _ in output_lines:
                f_out.write(raw_line)

        os.rename(temp_log, in_path)

        
        running_offset = 0
        indexed = []  
        for i, (ts, raw_line, _) in enumerate(output_lines):
            if i % 500 == 0:
                indexed.append((ts, running_offset, raw_line))
            running_offset += len(raw_line)

        indexed.sort(key=lambda x: x[0])

        with open(idx_path, "wb") as f_idx:
            for ts, offset, raw_line in indexed:
                crc32 = zlib.crc32(raw_line) & 0xFFFFFFFF
                f_idx.write(struct.pack("<QII", ts, offset, crc32))


if __name__ == "__main__":
    import subprocess
    subprocess.run(["pkill", "-f", "index.sh"], capture_output=True)

    manifest = json.load(open(os.path.join(BASE, "MANIFEST.json")))

    for shard_info in manifest["shards"]:
        sid = shard_info["shard_id"]
        print(f"Processing shard {sid} ({shard_info['delimiter']})...")
        process_shard(shard_info)

    print("Done.")