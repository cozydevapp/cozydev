#!/usr/bin/env python3
"""Append one Claude Code hook event to a JSON lines file.

Usage: python3 -I scripts/hooklog.py <log file>   (the event JSON is on stdin)

The record is the event JSON plus `t`, the time in epoch seconds. Text that
may be private is not kept: `prompt`, `tool_input`, `tool_response` and every
field whose name contains "message" are replaced by `<name>_len`, their length.
"""
import json
import sys
import time

REDACT_EXACT = {"prompt", "tool_input", "tool_response"}


def length(value):
    if isinstance(value, str):
        return len(value)
    return len(json.dumps(value, ensure_ascii=False))


def scrub(event):
    out = {}
    for key, value in event.items():
        if key in REDACT_EXACT or "message" in key.lower():
            out[key + "_len"] = length(value)
        else:
            out[key] = value
    return out


def main():
    if len(sys.argv) != 2:
        sys.stderr.write("usage: hooklog.py <log file>\n")
        return 2
    now = time.time()
    raw = sys.stdin.read()
    try:
        event = json.loads(raw)
        record = scrub(event) if isinstance(event, dict) else {"event": event}
    except ValueError:
        record = {"unparsed_len": len(raw)}
    record = {"t": now, **record}
    line = json.dumps(record, ensure_ascii=False) + "\n"
    with open(sys.argv[1], "a", encoding="utf-8") as f:
        f.write(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
