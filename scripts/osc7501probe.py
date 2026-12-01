#!/usr/bin/env python3
"""Run a command in a pty and log what it says over OSC 7501 and friends.

Usage: python3 -I scripts/osc7501probe.py --log <file> -- <command> [args...]

The probe is a transparent pty passthrough with three additions:
  * it answers the query `ESC ] 7501 ; ? ST` by writing the same sequence
    back to the child's pty, as a terminal that speaks the protocol would;
  * it removes every OSC 7501 sequence from what it passes to the screen;
  * it logs OSC 7501 reports and queries, OSC 0/2 titles and OSC 9/777
    notifications as JSON lines {t, kind, body, msg?, title?}. `t` is
    epoch seconds, so it lines up with the times in hooklog.py.

A sequence may be split across reads, so an unfinished OSC is carried over to
the next read. The carry is capped at 4096 bytes, the protocol's limit.
"""
import argparse
import base64
import fcntl
import json
import os
import pty
import select
import signal
import sys
import termios
import time
import tty

ESC = b"\x1b"
BEL = b"\x07"
ST = b"\x1b\\"
MAX_SEQ = 4096


def decode_b64(text):
    try:
        return base64.b64decode(text).decode("utf-8", "replace")
    except Exception:
        return None


class Scanner:
    """Splits child output into passed-on bytes and logged OSC events."""

    def __init__(self, log, answer):
        self.log = log
        self.answer = answer
        self.carry = b""

    def event(self, kind, body):
        rec = {"t": time.time(), "kind": kind, "body": body}
        if kind == "7501":
            for pair in body.split(":"):
                key, _, value = pair.partition("=")
                if key in ("msg", "title") and value:
                    decoded = decode_b64(value)
                    if decoded is not None:
                        rec[key] = decoded
        self.log.write(json.dumps(rec, ensure_ascii=False) + "\n")
        self.log.flush()

    def handle(self, seq_body):
        """Log one complete OSC body (without the framing). True if it is 7501."""
        num, _, rest = seq_body.partition(";")
        if num == "7501":
            if rest == "?":
                self.event("7501-query", rest)
                self.answer()
            else:
                self.event("7501", rest)
            return True
        if num in ("0", "2"):
            self.event("title" + num, rest)
        elif num in ("9", "777"):
            self.event("notify" + num, rest)
        return False

    def feed(self, data):
        buf = self.carry + data
        self.carry = b""
        out = bytearray()
        pos = 0
        while True:
            i = buf.find(b"\x1b]", pos)
            if i < 0:
                # A lone ESC at the very end may be the start of an OSC.
                if buf.endswith(ESC):
                    out += buf[pos:-1]
                    self.carry = ESC
                else:
                    out += buf[pos:]
                break
            out += buf[pos:i]
            bel = buf.find(BEL, i + 2)
            st = buf.find(ST, i + 2)
            ends = [(e, n) for e, n in ((bel, 1), (st, 2)) if e >= 0]
            if not ends:
                rest = buf[i:]
                if len(rest) <= MAX_SEQ:
                    self.carry = rest
                else:
                    out += rest  # longer than the protocol allows, pass it on
                break
            end, width = min(ends)
            body = buf[i + 2:end].decode("utf-8", "replace")
            if not self.handle(body):
                out += buf[i:end + width]
            pos = end + width
        return bytes(out)

    def flush(self):
        rest, self.carry = self.carry, b""
        return rest


def copy_winsize(src_fd, dst_fd):
    try:
        size = fcntl.ioctl(src_fd, termios.TIOCGWINSZ, b"\0" * 8)
        fcntl.ioctl(dst_fd, termios.TIOCSWINSZ, size)
    except OSError:
        pass


def write_all(fd, data):
    """Write every byte, continuing after partial writes and EINTR."""
    view = memoryview(data)
    while view:
        try:
            n = os.write(fd, view)
        except InterruptedError:
            continue
        view = view[n:]


def raise_exit(signo, _frame):
    raise SystemExit(128 + signo)


def reap(pid, abnormal):
    """Wait for the child. After an abnormal end, ask it to stop first."""
    if abnormal:
        try:
            os.kill(pid, signal.SIGTERM)
        except OSError:
            pass
        deadline = time.time() + 2.0
        while time.time() < deadline:
            done, wait_status = os.waitpid(pid, os.WNOHANG)
            if done:
                return wait_status
            time.sleep(0.05)
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass
    while True:
        try:
            return os.waitpid(pid, 0)[1]
        except InterruptedError:
            continue


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--log", required=True, help="JSON lines file to append to")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command
    if command and command[0] == "--":
        command = command[1:]
    if not command:
        parser.error("no command given after --")

    # Open the log before anything else changes, so a bad path fails cleanly.
    try:
        os.makedirs(os.path.dirname(os.path.abspath(args.log)), exist_ok=True)
        log = open(args.log, "a", encoding="utf-8")
    except OSError as err:
        sys.stderr.write(f"osc7501probe: cannot open log {args.log}: {err}\n")
        return 2

    pid, master = pty.fork()
    if pid == 0:
        try:
            os.execvp(command[0], command)
        except OSError as err:
            sys.stderr.write(f"osc7501probe: {command[0]}: {err}\n")
            os._exit(127)

    signal.signal(signal.SIGTERM, raise_exit)
    signal.signal(signal.SIGHUP, raise_exit)

    stdin_fd = sys.stdin.fileno()
    stdout_fd = sys.stdout.fileno()
    is_tty = os.isatty(stdin_fd)
    saved = termios.tcgetattr(stdin_fd) if is_tty else None
    abnormal = True
    scanner = None
    try:
        if is_tty:
            tty.setraw(stdin_fd)
            copy_winsize(stdin_fd, master)

        def on_winch(_signo, _frame):
            if is_tty:
                copy_winsize(stdin_fd, master)
                try:
                    os.kill(pid, signal.SIGWINCH)
                except OSError:
                    pass

        signal.signal(signal.SIGWINCH, on_winch)

        def answer():
            try:
                write_all(master, b"\x1b]7501;?\x1b\\")
            except OSError:
                pass  # the child is gone, the read side will notice

        scanner = Scanner(log, answer)
        watch = [master, stdin_fd]
        while True:
            try:
                ready, _, _ = select.select(watch, [], [])
            except InterruptedError:
                continue
            if master in ready:
                try:
                    data = os.read(master, 65536)
                except OSError:
                    data = b""  # EIO is how a pty reports that the child is gone
                if not data:
                    abnormal = False
                    break
                shown = scanner.feed(data)
                if shown:
                    write_all(stdout_fd, shown)
            if stdin_fd in ready:
                data = os.read(stdin_fd, 65536)
                if not data:
                    watch.remove(stdin_fd)  # stdin closed, keep reading the child
                else:
                    try:
                        write_all(master, data)
                    except OSError:
                        pass
    finally:
        try:
            if scanner is not None:
                tail = scanner.flush()
                if tail:
                    write_all(stdout_fd, tail)
        except OSError:
            pass
        if is_tty:
            termios.tcsetattr(stdin_fd, termios.TCSADRAIN, saved)
        os.close(master)
        wait_status = reap(pid, abnormal)
        log.close()
    if os.WIFEXITED(wait_status):
        return os.WEXITSTATUS(wait_status)
    if os.WIFSIGNALED(wait_status):
        return 128 + os.WTERMSIG(wait_status)
    return 0


if __name__ == "__main__":
    sys.exit(main())
