#!/usr/bin/env python3
"""Append one agent hook event (Codex's or Claude Code's) to a JSON lines file.

Usage: python3 -I scripts/codexhooklog.py <log file> [--ps]   (the event JSON is on stdin)

The record is the event JSON plus `t`, the time in epoch seconds. As hooklog.py, `prompt` and every field whose
name contains "message" are replaced by `<name>_len`, their length. Unlike it, `tool_input` and `tool_response`
keep their shape with every string in them replaced by its length as "<n>", except the words a fixture needs
(`status`, `type`), so a plan's steps and their states can still be counted. With --ps the record also holds
`ps`: pid, ppid and command name of this process and each parent up to launchd.

It is a probe's tool: the raw log still holds paths (`cwd`, `transcript_path`) and is deleted after the probe.
"""
import json
import os
import subprocess
import sys
import time

KEEP_WORDS = {"status", "type"}


def length(value):
    if isinstance(value, str):
        return len(value)
    return len(json.dumps(value, ensure_ascii=False))


def shape(value, key=None):
    if isinstance(value, dict):
        return {k: shape(v, k) for k, v in value.items()}
    if isinstance(value, list):
        return [shape(v) for v in value]
    if isinstance(value, str):
        return value if key in KEEP_WORDS else "<%d>" % len(value)
    return value


def scrub(event):
    out = {}
    for key, value in event.items():
        if key == "prompt" or "message" in key.lower():
            out[key + "_len"] = length(value)
        elif key in ("tool_input", "tool_response"):
            out[key] = shape(value)
        else:
            out[key] = value
    return out


def chain():
    rows = []
    pid = os.getpid()
    while pid > 1 and len(rows) < 30:
        try:
            line = subprocess.run(["ps", "-o", "pid=,ppid=,comm=", "-p", str(pid)],
                                  capture_output=True, text=True, timeout=1).stdout.strip()
        except Exception:
            break
        if not line:
            break
        parts = line.split(None, 2)
        rows.append({"pid": int(parts[0]), "ppid": int(parts[1]), "comm": parts[2] if len(parts) > 2 else ""})
        pid = int(parts[1])
    return rows


def main():
    args = sys.argv[1:]
    with_ps = "--ps" in args
    args = [a for a in args if a != "--ps"]
    if len(args) != 1:
        sys.stderr.write("usage: codexhooklog.py <log file> [--ps]\n")
        return 2
    now = time.time()
    raw = sys.stdin.read()
    try:
        event = json.loads(raw)
        record = scrub(event) if isinstance(event, dict) else {"event": event}
    except ValueError:
        record = {"unparsed_len": len(raw)}
    record = {"t": now, **record}
    if with_ps:
        record["ps"] = chain()
    with open(args[0], "a", encoding="utf-8") as f:
        f.write(json.dumps(record, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
