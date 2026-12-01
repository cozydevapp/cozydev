# Tests for serve.py: python3 -I site/tools/test_serve.py -v
#
# What is protected is that a video can be scrubbed (ranged requests get exactly those bytes and say so) and that the
# server hands out nothing from outside the folder it was given.
import http.client
import os
import socket
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
SCRIPT = os.path.join(HERE, "serve.py")


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class ServeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.folder = os.path.join(self.tmp.name, "root")
        os.makedirs(self.folder)
        with open(os.path.join(self.folder, "a.bin"), "wb") as f:
            f.write(bytes(range(256)))
        self.port = free_port()
        self.proc = subprocess.Popen([sys.executable, "-I", SCRIPT, self.folder, "--port", str(self.port)],
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(self.stop)
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", self.port), 0.2).close()
                return
            except OSError:
                time.sleep(0.05)
        self.fail("the server did not come up")

    def stop(self):
        self.proc.terminate()
        self.proc.wait(5)

    def write_beside_the_folder(self, name, text):
        with open(os.path.join(self.tmp.name, name), "w") as f:
            f.write(text)

    def get(self, path, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        c.request("GET", path, headers=headers or {})
        r = c.getresponse()
        body = r.read()
        c.close()
        return r.status, dict(r.getheaders()), body

    def test_a_ranged_request_gets_those_bytes_and_says_so(self):
        status, headers, body = self.get("/a.bin", {"Range": "bytes=10-19"})
        self.assertEqual(status, 206)
        self.assertEqual(body, bytes(range(10, 20)))
        self.assertEqual(headers["Content-Range"], "bytes 10-19/256")
        self.assertEqual(headers["Accept-Ranges"], "bytes")

    def test_a_range_ending_before_it_starts_is_ignored_and_the_whole_file_sent(self):
        status, _, body = self.get("/a.bin", {"Range": "bytes=100-50"})
        self.assertEqual(status, 200)
        self.assertEqual(body, bytes(range(256)))

    def test_a_path_outside_the_folder_is_not_served(self):
        self.write_beside_the_folder("secret.txt", "kept-outside")
        # http.client sends the path as given, dots and all
        status, _, body = self.get("/../secret.txt")
        self.assertEqual(status, 404)
        self.assertNotIn(b"kept-outside", body)

    def test_a_link_inside_the_folder_to_a_file_outside_it_answers_404_and_the_server_goes_on(self):
        self.write_beside_the_folder("secret.txt", "kept-outside")
        os.symlink(os.path.join(self.tmp.name, "secret.txt"), os.path.join(self.folder, "link.txt"))
        status, _, body = self.get("/link.txt")
        self.assertEqual(status, 404)
        self.assertNotIn(b"kept-outside", body)
        self.assertEqual(self.get("/a.bin")[0], 200)


if __name__ == "__main__":
    unittest.main()
