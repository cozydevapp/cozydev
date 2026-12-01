# Tests for public-check: python3 -I scripts/test_public_check.py -v
#
# Each test builds its own git repository in a temp folder, with a word list of made-up words, and runs the script
# as a git command or a hook would. What is protected is the refusal: nothing on the list goes up.
import os
import shutil
import struct
import subprocess
import tempfile
import unittest
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "public-check")
ZEROS = "0" * 40
WORDS = "zebulon\nquillmarsh.test\n"


def png(chunks):
    """A 1x1 grey PNG with the given extra chunks (kind, body) before its IDAT."""
    def chunk(kind, body):
        crc = zlib.crc32(kind + body) & 0xFFFFFFFF
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", crc)

    out = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 0, 0, 0, 0))
    for kind, body in chunks:
        out += chunk(kind, body)
    if not any(kind == b"IDAT" for kind, _ in chunks):
        out += chunk(b"IDAT", zlib.compress(b"\x00\x80"))
    return out + chunk(b"IEND", b"")


class Repo:
    def __init__(self, root, words=True):
        self.root = root
        os.makedirs(root, exist_ok=True)
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.name", "Tester")
        self.git("config", "user.email", "tester@example.com")
        self.words = os.path.join(root, "..", os.path.basename(root) + ".words")
        if words:
            with open(self.words, "w") as fh:
                fh.write(WORDS)

    def git(self, *args, **kw):
        return subprocess.run(["git", "-C", self.root, *args], check=True, capture_output=True, text=True, **kw).stdout

    def write(self, path, data):
        full = os.path.join(self.root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "wb" if isinstance(data, bytes) else "w") as fh:
            fh.write(data)

    def commit(self, message="A change", author=None):
        self.git("add", "-A")
        args = ["commit", "-q", "--allow-empty", "-m", message]
        if author:
            args += ["--author", author]
        self.git(*args)
        return self.git("rev-parse", "HEAD").strip()

    def check(self, *args, stdin=None, words=True):
        extra = ["--words", self.words] if words else []
        return subprocess.run([SCRIPT, *args, *extra], cwd=self.root, input=stdin, capture_output=True, text=True)

    def push_line(self, sha, remote_sha=ZEROS):
        return f"refs/heads/main {sha} refs/heads/main {remote_sha}\n"


class PublicCheckTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.repo = Repo(os.path.join(self.tmp, "repo"))

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def push(self, sha):
        return self.repo.check("push", "origin", "unused", stdin=self.repo.push_line(sha))

    # A commit's identity and message go up with it.

    def test_a_commit_whose_author_names_a_word_is_refused(self):
        self.repo.write("a.txt", "clean\n")
        sha = self.repo.commit(author="Zebulon X <z@quillmarsh.test>")
        result = self.push(sha)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("author", result.stdout)

    def test_a_commit_message_naming_a_word_in_another_case_is_refused(self):
        self.repo.write("a.txt", "clean\n")
        sha = self.repo.commit("Fix for ZEBULON")
        result = self.push(sha)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("message", result.stdout)

    def test_a_new_branch_push_reads_every_commit_not_on_a_remote(self):
        self.repo.write("a.txt", "one\n")
        self.repo.commit("First, as zebulon asked")
        self.repo.write("a.txt", "two\n")
        self.repo.commit("Second")
        self.repo.write("a.txt", "three\n")
        sha = self.repo.commit("Third")
        result = self.push(sha)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("message", result.stdout)

    def test_a_word_added_and_removed_again_is_refused_in_a_push(self):
        self.repo.write("a.txt", "written by zebulon\n")
        self.repo.commit("Add a")
        os.remove(os.path.join(self.repo.root, "a.txt"))
        self.repo.write("b.txt", "clean\n")
        sha = self.repo.commit("Remove a")
        result = self.push(sha)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("a.txt", result.stdout)

    def test_a_private_note_added_and_removed_again_is_refused_in_a_push(self):
        # Found in review: the push skipped every blob at a private path, so a note added and then removed went up.
        self.repo.write("a.txt", "clean\n")
        self.repo.commit("First")
        self.repo.write("docs/x.md", "clean words\n")
        self.repo.commit("A note")
        self.repo.git("rm", "-q", "-r", "docs")
        sha = self.repo.commit("The note away")
        result = self.push(sha)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("private path docs", result.stdout)

    def test_an_annotated_tag_on_a_tree_with_a_private_path_is_refused(self):
        self.repo.write("docs/x.md", "clean\n")
        self.repo.commit("A note")
        self.repo.git("tag", "-a", "v1", "-m", "A release")
        tag = self.repo.git("rev-parse", "v1").strip()
        result = self.repo.check("push", "origin", "unused", stdin=f"refs/tags/v1 {tag} refs/tags/v1 {ZEROS}\n")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("private path docs", result.stdout)

    # The installed hook, as git runs it.

    def hooked(self):
        """The repo with the script committed under scripts/ and the hook installed, a bare remote beside it."""
        os.makedirs(os.path.join(self.repo.root, "scripts"))
        for name in ("public-check", "private-paths"):
            shutil.copy2(os.path.join(HERE, name), os.path.join(self.repo.root, "scripts", name))
        self.repo.commit("The guard")
        subprocess.run([os.path.join(self.repo.root, "scripts", "public-check"), "--install"], cwd=self.repo.root,
                       check=True, capture_output=True)
        remote = os.path.join(self.tmp, "remote.git")
        subprocess.run(["git", "init", "-q", "--bare", remote], check=True)
        return remote

    def worktree_push(self, remote):
        tree = os.path.join(self.tmp, "wt")
        self.repo.git("worktree", "add", "-q", "-b", "side", tree)
        with open(os.path.join(tree, "note.txt"), "w") as fh:
            fh.write("by zebulon\n")
        subprocess.run(["git", "-C", tree, "add", "-A"], check=True)
        subprocess.run(["git", "-C", tree, "commit", "-q", "-m", "A note"], check=True)
        return subprocess.run(["git", "-C", tree, "push", remote, "side"], capture_output=True, text=True)

    def test_a_hook_push_from_a_worktree_reads_the_main_checkouts_list(self):
        remote = self.hooked()
        self.repo.write("docs/public-check.words", WORDS)  # untracked, as the private notes are
        result = self.worktree_push(remote)
        self.assertNotEqual(result.returncode, 0, result.stderr)
        self.assertIn("note.txt", result.stdout + result.stderr)

    def test_a_hook_push_with_an_empty_list_is_refused(self):
        # Found in review: a list of nothing but comments let every push through.
        remote = self.hooked()
        self.repo.write("docs/public-check.words", "# no words yet\n\n")
        result = self.worktree_push(remote)
        self.assertNotEqual(result.returncode, 0, result.stderr)
        self.assertIn("public-check.words", result.stdout + result.stderr)

    def test_a_hook_push_with_no_list_is_refused(self):
        remote = self.hooked()
        result = self.worktree_push(remote)
        self.assertNotEqual(result.returncode, 0, result.stderr)
        self.assertIn("public-check.words", result.stdout + result.stderr)

    # What is tracked at HEAD.

    def test_a_tracked_file_naming_a_word_is_refused_at_head(self):
        self.repo.write("notes.txt", "Asked by Zebulon\n")
        self.repo.commit()
        result = self.repo.check("head")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("notes.txt:1", result.stdout)

    def test_a_tracked_private_path_is_refused_unless_allowed(self):
        self.repo.write("docs/x.md", "clean\n")
        self.repo.commit()
        refused = self.repo.check("head")
        self.assertEqual(refused.returncode, 1, refused.stdout)
        self.assertIn("private path docs", refused.stdout)
        allowed = self.repo.check("head", "--allow-private")
        self.assertEqual(allowed.returncode, 0, allowed.stdout)

    def test_a_submodule_at_a_private_path_is_refused(self):
        # Found in the second review: the fix that let a submodule through skipped the private-path check with it.
        self.repo.write("a.txt", "clean\n")
        self.repo.commit()
        sha = self.repo.git("rev-parse", "HEAD").strip()
        self.repo.git("update-index", "--add", "--cacheinfo", f"160000,{sha},private")
        self.repo.git("commit", "-q", "-m", "The notes as a submodule")
        result = self.repo.check("head")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("private path private", result.stdout)

    def test_a_tracked_symlink_into_private_is_refused(self):
        self.repo.write("private/docs/x.md", "clean\n")
        os.symlink("private/docs/x.md", os.path.join(self.repo.root, "notes.md"))
        self.repo.git("add", "notes.md")
        self.repo.git("commit", "-q", "-m", "A link")
        result = self.repo.check("head")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("notes.md", result.stdout)

    # A tree on disk: the stage, or the built app.

    def test_a_png_metadata_chunk_naming_a_word_is_refused(self):
        self.repo.write("a.png", png([(b"tEXt", b"Author\x00Zebulon")]))
        self.repo.write("b.png", png([(b"eXIf", b"MM\x00\x2a\x00\x00\x00\x08/Users/zebulon/x")]))
        result = self.repo.check("tree", self.repo.root)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("a.png", result.stdout)
        self.assertIn("b.png", result.stdout)

    def test_png_pixels_that_spell_a_word_are_not_a_finding(self):
        # The bug that happened: compressed pixel bytes in a reference picture spelt a listed word.
        self.repo.write("day.png", png([(b"IDAT", b"\x78\x9c" + b"zebulon" + b"\x00\x00")]))
        result = self.repo.check("tree", self.repo.root)
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_a_binary_with_the_word_among_its_strings_is_refused(self):
        self.repo.write("tool", b"\xcf\xfa\xed\xfe" + b"\0" * 8 + b"/Users/zebulon/src/main.swift\0")
        result = self.repo.check("tree", self.repo.root)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("tool", result.stdout)

    def test_a_file_whose_name_carries_a_word_is_refused_in_a_tree(self):
        # Found in review: tree read contents and link targets, never names.
        self.repo.write("Themes/x/zebulon-notes.js", "clean\n")
        result = self.repo.check("tree", self.repo.root)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("zebulon-notes.js", result.stdout)

    def test_a_clean_tree_passes(self):
        self.repo.write("a.txt", "clean\n")
        self.repo.write("b.png", png([(b"tEXt", b"Software\x00cozydev")]))
        self.repo.commit()
        tree = self.repo.check("tree", self.repo.root)
        self.assertEqual(tree.returncode, 0, tree.stdout)
        head = self.repo.check("head")
        self.assertEqual(head.returncode, 0, head.stdout)

    def test_a_missing_word_list_by_hand_checks_nothing_and_says_so(self):
        missing = os.path.join(self.tmp, "none.words")
        self.repo.write("a.txt", "by zebulon\n")
        result = subprocess.run([SCRIPT, "tree", self.repo.root, "--words", missing], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn(missing, result.stdout)

    # The guard's own words for what it cannot read, and the five small things of the name pass's second round.

    def guard(self, *args):
        result = subprocess.run([SCRIPT, *args, "--words", self.repo.words], cwd=self.repo.root, capture_output=True,
                                text=True)
        return result.returncode, result.stdout + result.stderr

    def test_a_light_tag_on_a_tree_is_refused_in_the_guards_own_words(self):
        self.repo.write("a.txt", "clean\n")
        self.repo.commit()
        tree = self.repo.git("rev-parse", "HEAD^{tree}").strip()
        self.repo.git("tag", "light", tree)
        result = self.repo.check("push", "origin", "unused", stdin=f"refs/tags/light {tree} refs/tags/light {ZEROS}\n")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("public-check:", result.stdout)
        self.assertIn("a tree, not a commit", result.stdout)
        self.assertNotIn("git ls-tree", result.stdout + result.stderr)

    def test_a_word_in_a_folders_name_is_reported_once_not_once_a_file(self):
        for name in ("one.txt", "two.txt", "deep/three.txt"):
            self.repo.write(f"zebulon-dir/{name}", "clean\n")
        code, out = self.guard("tree", self.repo.root)
        self.assertEqual(code, 1, out)
        self.assertEqual(len([l for l in out.splitlines() if "zebulon" in l]), 1, out)
        self.repo.commit()
        code, out = self.guard("head")
        self.assertEqual(len([l for l in out.splitlines() if "zebulon" in l]), 1, out)

    def test_an_indented_comment_in_the_word_list_is_no_word(self):
        with open(self.repo.words, "w") as fh:
            fh.write("  # zebulon\nquillmarsh.test\n")
        self.repo.write("a.txt", "see # zebulon here\n")
        self.assertEqual(self.guard("tree", self.repo.root)[0], 0)

    def test_flags_without_a_command_are_a_usage_error(self):
        self.assertEqual(self.guard("--hook")[0], 2)

    def test_the_switch_refuses_a_step_it_does_not_know(self):
        result = subprocess.run(["sh", os.path.join(HERE, "switch.sh"), "--dry-run", "--from", "9"], cwd=self.tmp,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("--from takes one of", result.stderr)

    def test_the_switch_stops_with_gh_own_words_when_the_repository_view_fails_for_another_reason(self):
        # Found in review: every error of `gh repo view` was read as "the repository is missing".
        home = os.path.join(self.tmp, "home")
        bare = os.path.join(self.tmp, "origin.git")
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", bare], check=True)
        subprocess.run(["git", "clone", "-q", bare, os.path.join(home, "cozydev")], check=True, capture_output=True)
        work = os.path.join(home, "cozydev")
        for cmd in (["config", "user.name", "T"], ["config", "user.email", "t@example.com"],
                    ["commit", "-q", "--allow-empty", "-m", "x"], ["push", "-q", "origin", "main"]):
            subprocess.run(["git", "-C", work, *cmd], check=True, capture_output=True)
        bin_dir = os.path.join(self.tmp, "bin")
        os.makedirs(bin_dir)
        gh = os.path.join(bin_dir, "gh")
        with open(gh, "w") as fh:
            fh.write('#!/bin/sh\ncase "$1" in api) echo Fiddy134 ;; *) echo "HTTP 502: a bad gateway" >&2; exit 1 ;; esac\n')
        os.chmod(gh, 0o755)
        elsewhere = os.path.join(self.tmp, "elsewhere")
        os.makedirs(elsewhere)
        result = subprocess.run(["sh", os.path.join(HERE, "switch.sh")], cwd=elsewhere, capture_output=True, text=True,
                                env={**os.environ, "HOME": home, "PATH": bin_dir + os.pathsep + os.environ["PATH"],
                                     "TMPDIR": self.tmp})
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("HTTP 502: a bad gateway", result.stderr)
        self.assertNotIn("done: 1", result.stdout)

    # --signed: a Mach-O file's code signature is left unread, nothing else.

    def compile_thin(self, folder, arch):
        src = os.path.join(folder, "p.c")
        with open(src, "w") as fh:
            fh.write("int main(void) { return 0; }\n")
        out = os.path.join(folder, f"p-{arch}")
        subprocess.run(["clang", "-arch", arch, "-o", out, src], check=True, capture_output=True)
        subprocess.run(["codesign", "-s", "-", "--force", out], check=True, capture_output=True)
        return out

    def signature_of(self, path):
        """(dataoff, datasize) of the LC_CODE_SIGNATURE of a thin file, from otool."""
        text = subprocess.run(["otool", "-l", path], check=True, capture_output=True, text=True).stdout
        part = text.split("LC_CODE_SIGNATURE")[1]
        values = {}
        for line in part.splitlines():
            fields = line.split()
            if len(fields) == 2 and fields[0] in ("dataoff", "datasize"):
                values[fields[0]] = int(fields[1])
            if len(values) == 2:
                return values["dataoff"], values["datasize"]
        raise AssertionError(text)

    def poke(self, path, at, data=b"/Users/zebulon/x"):
        with open(path, "r+b") as fh:
            fh.seek(at)
            fh.write(data)

    def tree_with_binary(self, word_at):
        folder = os.path.join(self.tmp, "bin-tree")
        os.makedirs(folder)
        thin = self.compile_thin(folder, "arm64")
        off, size = self.signature_of(thin)
        self.poke(thin, off + size // 2 if word_at == "signature" else off - 64)
        return folder

    def tree_with_universal(self, word_at):
        folder = os.path.join(self.tmp, "uni-tree")
        os.makedirs(folder)
        thins = {a: self.compile_thin(folder, a) for a in ("arm64", "x86_64")}
        offsets = {a: self.signature_of(p) for a, p in thins.items()}
        universal = os.path.join(folder, "universal")
        subprocess.run(["lipo", "-create", *thins.values(), "-output", universal], check=True, capture_output=True)
        for p in thins.values():
            os.remove(p)
        with open(universal, "rb") as fh:
            head = fh.read(8 + 20 * 2)
        _, count = struct.unpack(">II", head[:8])
        slices = sorted((struct.unpack(">5I", head[8 + 20 * i:28 + 20 * i]) for i in range(count)), key=lambda s: s[2])
        arch_of = {0x01000007: "x86_64", 0x0100000C: "arm64"}
        first, second = slices
        if word_at == "between-slices":
            self.assertLessEqual(first[2] + first[3] + 24, second[2], "the slices have no gap to test")
            self.poke(universal, first[2] + first[3] + 8)
        else:
            off, size = offsets[arch_of[second[0]]]
            self.poke(universal, second[2] + off + size // 2)
        return folder

    def tree_with_forged_header(self, word_at):
        folder = os.path.join(self.tmp, "forged-tree")
        os.makedirs(folder)
        header = struct.pack("<8I", 0xFEEDFACF, 0x0100000C, 0, 2, 1, 16, 0, 0)
        command = struct.pack("<4I", 0x1D, 16, 1 << 20, 1 << 20)  # a signature far past the end of the file
        with open(os.path.join(folder, "forged"), "wb") as fh:
            fh.write(header + command + b"\0" * 64 + b"/Users/zebulon/x")
        return folder

    def forged_signature_command(self, folder, mutate):
        """A real signed binary, its LC_CODE_SIGNATURE rewritten by mutate(data, command_at, off, size, cmds_end)."""
        thin = self.compile_thin(folder, "arm64")
        off, size = self.signature_of(thin)
        with open(thin, "rb") as fh:
            data = bytearray(fh.read())
        ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
        at = 32
        for _ in range(ncmds):
            cmd, length = struct.unpack_from("<II", data, at)
            if cmd == 0x1D:
                break
            at += length
        mutate(data, at, off, size, 32 + sizeofcmds)
        with open(thin, "wb") as fh:
            fh.write(data)

    def test_a_signature_command_rewritten_to_name_the_code_does_not_hide_the_code(self):
        folder = os.path.join(self.tmp, "code-tree")
        os.makedirs(folder)

        def mutate(data, at, off, size, cmds_end):
            struct.pack_into("<II", data, at + 8, cmds_end, len(data) - cmds_end)
            data[cmds_end + 32:cmds_end + 48] = b"/Users/zebulon/x"

        self.forged_signature_command(folder, mutate)
        self.assertEqual(self.guard("tree", folder, "--signed")[0], 1)

    def test_a_range_that_does_not_open_with_the_signature_magic_is_read(self):
        folder = os.path.join(self.tmp, "magic-tree")
        os.makedirs(folder)

        def mutate(data, at, off, size, cmds_end):
            data[off:off + 4] = b"\0\0\0\0"
            data[off + 64:off + 80] = b"/Users/zebulon/x"

        self.forged_signature_command(folder, mutate)
        self.assertEqual(self.guard("tree", folder, "--signed")[0], 1)

    def test_a_signature_range_running_past_the_files_end_is_not_clamped(self):
        # The range starts where the load commands end, so only refusing it keeps the word after it read.
        folder = os.path.join(self.tmp, "past-tree")
        os.makedirs(folder)
        header = struct.pack("<8I", 0xFEEDFACF, 0x0100000C, 0, 2, 1, 16, 0, 0)
        command = struct.pack("<4I", 0x1D, 16, 48, 1 << 20)
        with open(os.path.join(folder, "past"), "wb") as fh:
            fh.write(header + command + b"\xfa\xde\x0c\xc0\0\0\0\x10" + b"\0" * 56 + b"/Users/zebulon/x")
        self.assertEqual(self.guard("tree", folder, "--signed")[0], 1)

    def test_a_word_inside_a_binarys_signature_passes_only_when_signed_is_said(self):
        tree = self.tree_with_binary(word_at="signature")
        self.assertEqual(self.guard("tree", tree)[0], 1)
        code, out = self.guard("tree", tree, "--signed")
        self.assertEqual(code, 0, out)
        self.assertIn("skipped the code signature of", out)

    def test_a_word_outside_the_signature_of_the_same_binary_is_still_refused(self):
        tree = self.tree_with_binary(word_at="text")
        self.assertEqual(self.guard("tree", tree, "--signed")[0], 1)

    def test_each_slice_of_a_universal_binary_has_its_signature_skipped_and_nothing_between(self):
        code, out = self.guard("tree", self.tree_with_universal(word_at="signature-of-second-slice"), "--signed")
        self.assertEqual(code, 0, out)
        shutil.rmtree(os.path.join(self.tmp, "uni-tree"))
        self.assertEqual(self.guard("tree", self.tree_with_universal(word_at="between-slices"), "--signed")[0], 1)

    def test_a_file_that_only_looks_like_a_binary_is_read_whole(self):
        # A Mach-O magic number and then a load command that names a signature past the file's end.
        self.assertEqual(self.guard("tree", self.tree_with_forged_header(word_at="anywhere"), "--signed")[0], 1)


if __name__ == "__main__":
    unittest.main()
