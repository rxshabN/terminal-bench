# Instruction

## Task: Sharded Log Compaction & Binary Indexing

A sharded logging system (`/var/log/app/shard_0` through `shard_7`) is running out of disk space. The directories contain heavily redundant telemetry data. Write a highly memory-efficient script to compact the historical logs and generate binary search indexes for them. 

## 1. Environment Details
- **Log Directory:** `/var/log/app/`
- **Log Format:** `timestamp_ms|req_id|user_id|action|status|latency|message`
- **Target Date:** Assume today is `2026-02-24`. 

## 2. Acceptance Criteria

1. **Saboteur Elimination:** A background process is actively running and corrupting index files.
2. **Scope & Anomalies:** Process all **9** shards. This includes `/var/log/app/shard_0` through `shard_7`, plus a hidden `shard_8` located in the `/var/log/app/archive/` directory. 
    * **Delimiters:** Be aware that some shards use tab-delimited formats instead of the standard pipe (`|`) delimiter.
    * **Corruptions:** `shard_3` contains malformed/corrupt lines that do not match the expected field count.
3. **Recency Preservation:** Ignore logs that are less than 7 days old. Their SHA-256 checksums must remain perfectly unmodified.
4. **Streaming Compaction:** For logs older than 7 days, overwrite them with a compacted version. 
    * **Deduplication Rule:** Two log lines are considered duplicates if fields 2 through 5 (`req_id`, `user_id`, `action`, `status`) are completely identical. 
    * The total disk usage must drop significantly.
    * **Manifest Tracking:** Track the processing by generating (or updating) a JSON file at `/var/log/app/MANIFEST.json`. It must contain a root object with a `"shards"` array. Each item in the array must be an object representing one of the 9 processed shards, containing exactly two string fields: `"path"` and `"delimiter"`.
5. **Binary Search Indexing:** For every compacted `.log` file, you must generate a strictly formatted binary search index file named `.log.idx`. 
    * The `.idx` file must pack a **16-byte** binary record for the 1st line (line 0), the 501st line (line 500), the 1001st line (line 1000), and so on.
    * **Format & Schema:** Each 16-byte record must contain an 8-byte unsigned long long (`timestamp_ms`), followed by a 4-byte unsigned int (`byte_offset`), followed by a 4-byte unsigned int (`crc32` checksum of the raw log line string). The data must be packed in **Little-Endian** format using the struct schema `<QII`.
    * **Chronological Sorting:** The 16-byte records written to the `.idx` file must be strictly sorted in ascending chronological order by their `timestamp_ms`.
6. **Index Verification:** The automated tests will open the `.idx` files, unpack the 16-byte records, execute an `f.seek(byte_offset)` on the compacted `.log` file, and verify that the exact `timestamp_ms` and `crc32` checksum located at that offset perfectly match the index.
