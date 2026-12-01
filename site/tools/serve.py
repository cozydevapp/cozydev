#!/usr/bin/env python3
"""Serves a built site on this Mac and the local network: python3 -I site/tools/serve.py [<dir>] [--port 8000]

Answers `Range: bytes=a-b`, `a-` and `-n` (a phone scrubs a video with them) and serves only files under its folder.
Standard library only.
"""
import argparse
import http.server
import os
import re
import socket
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
RANGE = re.compile(r"^bytes=(\d*)-(\d*)$")


class Handler(http.server.SimpleHTTPRequestHandler):
    def contained(self, path):
        base = os.path.realpath(self.directory)
        real = os.path.realpath(path)
        return real == base or real.startswith(base + os.sep)

    def send_head(self):
        header = self.headers.get("Range")
        path = self.translate_path(self.path)
        if not self.contained(path):           # a link that leads out of the folder: not here
            self.send_error(404, "File not found")
            return None
        m = RANGE.match(header.strip()) if header else None
        if not m or not os.path.isfile(path):
            return super().send_head()
        size = os.path.getsize(path)
        a, b = m.groups()
        if a == "" and b == "":
            return super().send_head()
        if a != "" and b != "" and int(b) < int(a):
            # A range whose end comes before its start is not a range at all: it is ignored and the whole file sent.
            return super().send_head()
        if a == "":
            start, end = max(0, size - int(b)), size - 1
        else:
            start, end = int(a), (min(int(b), size - 1) if b else size - 1)
        if start >= size or start > end:
            self.send_response(416)
            self.send_header("Content-Range", "bytes */%d" % size)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        f = open(path, "rb")
        f.seek(start)
        self.send_response(206)
        self.send_header("Content-Type", self.guess_type(path))
        self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self.send_header("Content-Length", str(end - start + 1))
        self.send_header("Accept-Ranges", "bytes")
        self.end_headers()
        self._left = end - start + 1
        return f

    def copyfile(self, source, outputfile):
        left = getattr(self, "_left", None)
        if left is None:
            return super().copyfile(source, outputfile)
        while left > 0:
            chunk = source.read(min(65536, left))
            if not chunk:
                break
            outputfile.write(chunk)
            left -= len(chunk)


def local_address():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))     # no packet is sent
        return s.getsockname()[0]
    except OSError:
        return None
    finally:
        s.close()


def main(argv):
    ap = argparse.ArgumentParser(prog="serve.py")
    ap.add_argument("dir", nargs="?", default=os.path.join(ROOT, "build", "site", "out"))
    ap.add_argument("--port", type=int, default=8000)
    args = ap.parse_args(argv)
    if not os.path.isdir(args.dir):
        print("serve: no such folder: %s" % args.dir, file=sys.stderr)
        return 1
    folder = os.path.abspath(args.dir)
    handler = lambda *a, **k: Handler(*a, directory=folder, **k)       # noqa: E731
    server = http.server.ThreadingHTTPServer(("", args.port), handler)
    port = server.server_address[1]
    print("http://localhost:%d/" % port, flush=True)
    ip = local_address()
    if ip:
        print("http://%s:%d/   (on the local network)" % (ip, port), flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
