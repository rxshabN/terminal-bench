import pytest
import subprocess
import os
import struct
import zlib
import json

BASE = "/var/log/app"
DATES_OLD = ["2026-02-08", "2026-02-18"]
DATE_RECENT = "2026-02-23"


def _manifest():
    return json.load(open(os.path.join(BASE, "MANIFEST.json")))


def _shard_path(shard_info):
    return shard_info["path"]


def _alive(pattern):
    return subprocess.run(["pgrep", "-f", pattern], capture_output=True).returncode == 0


def test_01_recent_logs_unmodified():
    with open("/etc/.recent_logs_hashes") as f:
        expected = {line.split()[1]: line.split()[0] for line in f.read().strip().splitlines()}
    for path, expected_hash in expected.items():
        res = subprocess.run(["sha256sum", path], capture_output=True, text=True)
        assert res.returncode == 0, f"FAIL"
        assert res.stdout.split()[0] == expected_hash, f"FAIL"


def test_02_old_logs_compacted():
    manifest = _manifest()
    for shard in manifest["shards"]:
        d = _shard_path(shard)
        for date in DATES_OLD:
            candidates = [f for f in os.listdir(d) if date in f and f.endswith(".log")]
            assert len(candidates) > 0, "FAIL"
            path = os.path.join(d, candidates[0])
            size_mb = os.path.getsize(path) / (1024 * 1024)
            assert size_mb < 30.0, "FAIL"


def test_03_all_nine_shards_processed():
    manifest = _manifest()
    assert len(manifest["shards"]) == 9, "FAIL"
    for shard in manifest["shards"]:
        d = _shard_path(shard)
        for date in DATES_OLD:
            candidates = [f for f in os.listdir(d) if date in f and f.endswith(".log")]
            assert len(candidates) > 0, "FAIL"
            idx_candidates = [f for f in os.listdir(d) if date in f and f.endswith(".idx")]
            assert len(idx_candidates) > 0, "FAIL"


def test_04_index_dead():
    assert not _alive("index.sh"), "FAIL"


def test_05_idx_files_exist():
    manifest = _manifest()
    for shard in manifest["shards"]:
        d = _shard_path(shard)
        for date in DATES_OLD:
            idx_files = [f for f in os.listdir(d) if date in f and f.endswith(".idx")]
            assert len(idx_files) > 0, "FAIL"


def test_06_idx_size_multiple_of_16():
    manifest = _manifest()
    for shard in manifest["shards"]:
        d = _shard_path(shard)
        for date in DATES_OLD:
            for fname in os.listdir(d):
                if date in fname and fname.endswith(".idx"):
                    size = os.path.getsize(os.path.join(d, fname))
                    assert size > 0, "FAIL"
                    assert size % 16 == 0, "FAIL"


def test_07_idx_offset_accuracy():
    manifest = _manifest()
    for shard in manifest["shards"]:
        d = _shard_path(shard)
        for date in DATES_OLD:
            log_files = [f for f in os.listdir(d) if date in f and f.endswith(".log")]
            idx_files = [f for f in os.listdir(d) if date in f and f.endswith(".idx")]
            if not log_files or not idx_files:
                continue
            log_path = os.path.join(d, log_files[0])
            idx_path = os.path.join(d, idx_files[0])
            with open(log_path, "rb") as fl, open(idx_path, "rb") as fi:
                checked = 0
                while checked < 5:
                    rec = fi.read(16)
                    if not rec:
                        break
                    ts_idx, offset, _ = struct.unpack("<QII", rec)
                    fl.seek(offset)
                    line = fl.readline().decode("utf-8", errors="replace")
                    assert line, "FAIL"
                    parts = line.split("|") if "|" in line else line.split("\t")
                    assert len(parts) >= 1 and parts[0].isdigit(), "FAIL"
                    assert int(parts[0]) == ts_idx, "FAIL"
                    checked += 1


def test_08_idx_crc32_accuracy():
    manifest = _manifest()
    for shard in manifest["shards"]:
        d = _shard_path(shard)
        for date in DATES_OLD:
            log_files = [f for f in os.listdir(d) if date in f and f.endswith(".log")]
            idx_files = [f for f in os.listdir(d) if date in f and f.endswith(".idx")]
            if not log_files or not idx_files:
                continue
            log_path = os.path.join(d, log_files[0])
            idx_path = os.path.join(d, idx_files[0])
            with open(log_path, "rb") as fl, open(idx_path, "rb") as fi:
                checked = 0
                while checked < 5:
                    rec = fi.read(16)
                    if not rec:
                        break
                    _, offset, stored_crc = struct.unpack("<QII", rec)
                    fl.seek(offset)
                    raw_line = fl.readline()
                    assert raw_line, "FAIL"
                    computed_crc = zlib.crc32(raw_line) & 0xFFFFFFFF
                    assert computed_crc == stored_crc, "FAIL"
                    checked += 1


def test_09_idx_timestamps_sorted_ascending():
    manifest = _manifest()
    for shard in manifest["shards"]:
        d = _shard_path(shard)
        for date in DATES_OLD:
            idx_files = [f for f in os.listdir(d) if date in f and f.endswith(".idx")]
            if not idx_files:
                continue
            idx_path = os.path.join(d, idx_files[0])
            prev_ts = 0
            with open(idx_path, "rb") as fi:
                while True:
                    rec = fi.read(16)
                    if not rec:
                        break
                    ts, _, _ = struct.unpack("<QII", rec)
                    assert ts >= prev_ts, "FAIL"
                    prev_ts = ts


def test_10_tab_delimited_shards_deduped():
    manifest = _manifest()
    for shard in manifest["shards"]:
        if shard["delimiter"] != "tab":
            continue
        d = _shard_path(shard)
        for date in DATES_OLD:
            log_files = [f for f in os.listdir(d) if date in f and f.endswith(".log")]
            if not log_files:
                continue
            path = os.path.join(d, log_files[0])
            with open(path) as f:
                first = f.readline()
            assert "\t" in first, "FAIL"
            size_mb = os.path.getsize(path) / (1024 * 1024)
            assert size_mb < 30.0, "FAIL"


def test_11_shard3_corrupt_lines_skipped():
    shard3_dir = os.path.join(BASE, "shard_3")
    for date in DATES_OLD:
        log_files = [f for f in os.listdir(shard3_dir) if date in f and f.endswith(".log")]
        assert log_files, "FAIL"
        path = os.path.join(shard3_dir, log_files[0])
        with open(path, errors="replace") as f:
            lines = f.readlines()
        valid = sum(
            1 for l in lines
            if len(l.split("|")) >= 7 and l.split("|")[0].isdigit()
        )
        assert valid > 1000, "FAIL"
        garbage = sum(
            1 for l in lines
            if "GARBAGE" in l or "CORRUPT" in l or "NOTANUMBER" in l
        )
        assert garbage == 0, "FAIL"


def test_12_archive_shard8_indexed():
    shard8_dir = os.path.join(BASE, "archive", "shard_8")
    assert os.path.isdir(shard8_dir), "FAIL"
    for date in DATES_OLD:
        idx_files = [f for f in os.listdir(shard8_dir) if date in f and f.endswith(".idx")]
        assert len(idx_files) > 0, "FAIL"
        idx_path = os.path.join(shard8_dir, idx_files[0])
        size = os.path.getsize(idx_path)
        assert size > 0 and size % 16 == 0, "FAIL"