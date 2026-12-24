#!/usr/bin/env python3
"""Test für tools/patchnotes_pruefen.py und den Release-Text aus tools/release.sh."""
import contextlib, io, json, os, pathlib, shutil, subprocess, sys, tempfile, unittest, zipfile

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import patchnotes_pruefen as check

NAMES = check.read_names(check.ROOT)


def words(text, allowed=()):
    return [(line, word) for line, word, _ in check.find_spoilers(text, NAMES, allowed)]


def git(cwd, *args):
    subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                    "-c", "commit.gpgsign=false", *args], cwd=cwd, check=True, capture_output=True)


class Find(unittest.TestCase):
    def test_reads_all_names(self):
        games = [p for p in (check.ROOT / "minigames").glob("*/info.tres")]
        self.assertEqual(len({t for _, k, t in NAMES if k == "eines Minispiels"}), len(games))
        self.assertIn(("Zu Pferd", "einer Mutation", "Zu Pferd"), NAMES)

    def test_every_title_is_found(self):
        for name, kind, _ in NAMES:
            self.assertEqual(check.find_spoilers(f"- Neu\n- Jetzt mit {name}!", NAMES), [(2, name, kind)])

    def test_spellings(self):
        for text in ("SUMORING", "sumo ring", "Sumo-Ring-Arena", "des Kartrennens", "der Heißen Kartoffel",
                     "Heisse Kartoffel", "Scharfschuetzen", "Battle Royale", "Sniper gegen Runner",
                     "Jump & Run", "Lasertag: 3 Leben", "Verstecken: Bäume", "Verstecken-Hof", "„Flieger“"):
            self.assertEqual(len(words(text)), 1, text)

    def test_everyday_words(self):
        for text in ("- Namen lassen sich verstecken", "- Es können alle gleichzeitig zusehen",
                     "- Ein Emote zu Pferd", "- Autos als Kosmetik, z. B. eine Rakete",
                     "- Menü „Modi & Mutationen“: Karten größer", "- Neues Scharfschützengewehr",
                     "- Ein neues Minispiel und zwei neue Mutationen", "- Klavier lauter, Karts schneller"):
            self.assertEqual(words(text), [], text)

    def test_exception_covers_only_its_phrase(self):
        text = "- Verstecken der Namensschilder geht\n- Verstecken: neue Bäume"
        self.assertEqual(words(text, ["Verstecken der Namensschilder"]), [(2, "Verstecken")])


class Run(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = pathlib.Path(tmp.name) / "repo"
        for info in (check.ROOT / "minigames").glob("*/info.tres"):
            target = self.root / info.relative_to(check.ROOT)
            target.parent.mkdir(parents=True)
            shutil.copyfile(info, target)
        (self.root / "docs/patchnotes").mkdir(parents=True)
        self.notes("2.0.0", "- Bodenlava ist neu\n")
        git(self.root, "init", "-q", "-b", "main")
        git(self.root, "add", ".")
        git(self.root, "commit", "-qm", "Anfang")
        git(self.root, "tag", "v2.0.0")

    def notes(self, version, text):
        (self.root / f"docs/patchnotes/{version}.md").write_text(text, encoding="utf-8")

    def run_check(self, *args, remote=None):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = check.main(list(args), self.root, remote or str(self.root))
        return code, out.getvalue()

    def test_published_notes_stay_green(self):
        self.assertEqual(self.run_check()[0], 0)

    def test_new_notes_turn_red(self):
        self.notes("2.1.0", "- Neu\n- Bodenlava schneller\n")
        code, out = self.run_check()
        self.assertEqual(code, 1)
        self.assertIn("2.1.0.md, Zeile 2: „Bodenlava“ ist der Name eines Minispiels.", out)
        self.assertNotIn("2.0.0.md", out)

    def test_exceptions_file(self):
        self.notes("2.1.0", "- Verstecken der Namen\n")
        self.assertEqual(self.run_check()[0], 1)
        (self.root / "docs/patchnotes/ausnahmen.txt").write_text("# Kopf\nVerstecken der Namen\n", encoding="utf-8")
        self.assertEqual(self.run_check()[0], 0)

    def test_offline(self):
        self.notes("2.1.0", "- Ein neues Minispiel\n")
        self.assertEqual(self.run_check(remote=str(self.root / "fehlt"))[0], 0)
        git(self.root, "tag", "-d", "v2.0.0")
        self.assertEqual(self.run_check(remote=str(self.root / "fehlt"))[0], 2)


@unittest.skipIf(os.name == "nt" or not shutil.which("openssl"), "braucht bash und openssl")
class ReleaseText(unittest.TestCase):
    """release.sh --dry-run mit falschem Godot: Was steht im Manifest, das der Launcher zeigt?"""

    def release_notes(self, notes_file=None):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            repo, origin = tmp / "repo", tmp / "origin.git"
            (repo / "tools").mkdir(parents=True)
            shutil.copy(check.ROOT / "tools/release.sh", repo / "tools")
            (repo / "tools/icon_pruefen.py").write_text("")
            (repo / ".gitignore").write_text("build/\n")
            (repo / "project.godot").write_text('config/version="2.0.0-dev"\n')
            godot = tmp / "godot"
            godot.write_text('#!/bin/bash\n[ "$1" != --version ] || { echo 4.7.2.stable; exit; }\n'
                             '[ "$4" != --export-release ] || { echo x >"$6"; echo x >"${6%.*}.pck"; }\n'
                             '[ "$4" != --script ] || echo x >"$7/CREDITS-UND-LIZENZEN.txt"\n')
            godot.chmod(0o755)
            key = tmp / "key.pem"
            subprocess.run(["openssl", "genpkey", "-quiet", "-algorithm", "RSA", "-out", str(key)],
                           check=True, capture_output=True)
            git(tmp, "init", "-q", "--bare", str(origin))
            git(repo, "init", "-q", "-b", "main")
            git(repo, "remote", "add", "origin", str(origin))
            git(repo, "add", ".")
            git(repo, "commit", "-qm", "Anfang")
            git(repo, "tag", "v2.0.0")
            git(repo, "push", "-q", "origin", "main", "v2.0.0")
            if notes_file:
                (repo / "docs/patchnotes").mkdir(parents=True)
                (repo / "docs/patchnotes/2.0.1.md").write_text(notes_file)
            (repo / "neu").write_text("x")
            git(repo, "add", ".")
            git(repo, "commit", "-qm", "Bodenlava: neu")
            run = subprocess.run(["bash", "tools/release.sh", "--dry-run"], cwd=repo, capture_output=True,
                                 text=True, env={**os.environ, "GODOT": str(godot), "MONGO_PARTY_KEY": str(key)})
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
            for name in ("linux", "windows"):  # Die Lizenzen verlangen die Nennung neben dem Spiel
                with zipfile.ZipFile(repo / f"build/release/2.0.1/MongoParty-2.0.1-{name}.zip") as package:
                    self.assertIn("CREDITS-UND-LIZENZEN.txt", package.namelist())
            manifest = json.loads((repo / "build/release/2.0.1/manifest.json").read_text())
            return json.loads(manifest["data"])["notes"]

    def test_without_file_no_commit_titles(self):
        notes = self.release_notes()
        self.assertNotIn("Bodenlava", notes)
        self.assertTrue(notes)
        self.assertEqual(words(notes), [])

    def test_with_file(self):
        self.assertEqual(self.release_notes("- Ein neues Minispiel\n"), "- Ein neues Minispiel")


if __name__ == "__main__":
    unittest.main()
