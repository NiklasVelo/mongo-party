#!/usr/bin/env python3
"""Inhalt der Serverpakete (tools/server_paket_packen.py) mit Ersatz für die gebauten Programme: genau die erlaubten Dateien, unter
Linux ausführbar, unter Windows mit Windows-Zeilenenden, nie mit Schlüssel oder Passwort. Dazu: Anleitungen und Vorlage nennen dieselben
Einstellungen, und die Exporteinstellungen lassen weg, was nicht auf fremde Rechner gehört."""
import configparser, pathlib, re, sys, tempfile, unittest, zipfile

sys.dont_write_bytecode = True
import server_paket_packen as packen

ROOT = packen.ROOT


class Package(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.build, self.out = pathlib.Path(self.tmp.name) / "bau", pathlib.Path(self.tmp.name) / "aus"
        for files in packen.FILES.values():
            for source in files.values():
                if isinstance(source, str):
                    path = self.build / source.removeprefix("build:")
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_bytes(b"Ersatz\n")
        # liegt herum, darf nicht mit
        for name in ("server-key.txt", "server-settings.cfg", "konten.db"):
            (self.build / "linux" / name).write_text("geheim")

    def pack(self):
        packen.main(self.build, self.out, "9.9.9")
        return {p: zipfile.ZipFile(self.out / f"MongoParty-Server-9.9.9-{p}.zip") for p in packen.FILES}

    def test_only_the_named_files(self):
        common = {"server-settings.template.cfg", "override.cfg", "ANLEITUNG.txt", "GUIDE.txt", "CREDITS-UND-LIZENZEN.txt"}
        extra = {"linux": {"MongoParty-Server.x86_64", "start-server.sh"},
                 "windows": {"MongoParty-Server.exe", "MongoParty-Server.console.exe", "MongoParty-Server.pck", "start-server.bat", "stop-server.bat"}}
        for platform, z in self.pack().items():
            self.assertEqual({n.removeprefix("MongoParty-Server-9.9.9/") for n in z.namelist()}, common | extra[platform])
            for info in z.infolist():
                program = info.filename.endswith((".x86_64", ".sh"))
                self.assertEqual(info.external_attr >> 16 & 0o777, 0o755 if program else 0o644, info.filename)
        self.assertEqual(len((self.out / "SHA256SUMS.txt").read_text().splitlines()), 2)

    def test_line_ends(self):
        packed = self.pack()
        for name in ("start-server.bat", "stop-server.bat", "server-settings.template.cfg", "GUIDE.txt"):
            data = packed["windows"].read("MongoParty-Server-9.9.9/" + name)
            self.assertNotIn(b"\n", data.replace(b"\r\n", b""), name)
        self.assertNotIn(b"\r", packed["linux"].read("MongoParty-Server-9.9.9/start-server.sh"))
        self.assertEqual(packed["windows"].read("MongoParty-Server-9.9.9/MongoParty-Server.pck"), b"Ersatz\n")

    def test_batch_files_are_plain_ascii(self):
        for path in packen.KIT.glob("*.bat"):
            path.read_bytes().decode("ascii")  # sonst zeigt die Konsole vor chcp Buchstabensalat

    def test_never_with_secrets(self):
        for text in ("mongo-server-" + "a1B2" * 10, "password = kuchen", "Password = kuchen", " \tpassword=kuchen", "\ufeffpassword = kuchen", "x\nkey_file=server-key.txt", "-----BEGIN PRIVATE KEY-----", "-----BEGIN RSA PRIVATE KEY-----"):
            (self.build / "CREDITS-UND-LIZENZEN.txt").write_text(text)
            with self.assertRaises(SystemExit, msg=text):
                self.pack()

    def programs(self):
        for files in packen.FILES.values():
            for name, source in files.items():
                if name.endswith(packen.BINARY):
                    yield self.build / source.removeprefix("build:")

    def test_never_with_a_key_in_the_program(self):
        for path in self.programs():
            with self.subTest(path.name):
                path.write_bytes(b"\0\1" + b"mongo-server-" + b"a1B2" * 10 + b"\0")
                with self.assertRaises(SystemExit):
                    self.pack()
                path.write_bytes(b"Ersatz\n")
        self.pack()

    def test_program_with_the_texts_of_its_tls_library(self):
        data = b"\0\1-----BEGIN PRIVATE KEY-----\0-----BEGIN RSA PRIVATE KEY-----\0"  # steht in jeder Godot-Programmdatei
        for path in self.programs():
            path.write_bytes(data)
        packed = self.pack()
        self.assertEqual(packed["linux"].read("MongoParty-Server-9.9.9/MongoParty-Server.x86_64"), data)
        self.assertEqual(packed["windows"].read("MongoParty-Server-9.9.9/MongoParty-Server.exe"), data)

    def test_same_settings_everywhere(self):
        code = (ROOT / "core/server_config.gd").read_text(encoding="utf-8")
        keys = re.findall(r'"(\w+)"', re.search(r"const KEYS: Array\[String\] = \[(.*)\]", code)[1])
        self.assertEqual(len(keys), 9)
        template = re.findall(r"^(\w+) =", (packen.KIT / "server-settings.template.cfg").read_text(encoding="utf-8"), re.M)
        self.assertEqual(sorted(template), sorted(keys))
        for guide in ("docs/server-hosten.md", "docs/server-hosting.en.md"):
            text = (ROOT / guide).read_text(encoding="utf-8")
            for key in keys:
                self.assertIn(f"`{key}`", text, guide)

    def test_export_presets(self):
        presets = configparser.RawConfigParser(strict=False)
        presets.read_string((ROOT / "export_presets.cfg").read_text(encoding="utf-8"))
        names = {presets[s]["name"].strip('"'): presets[s] for s in presets.sections() if re.fullmatch(r"preset\.\d+", s)}
        for name, game in (("Linux Server", "Linux"), ("Windows Server", "Windows")):
            self.assertEqual(names[name]["dedicated_server"], "true")
            self.assertEqual(names[name]["include_filter"], names[game]["include_filter"], "neue Dateien des Spiels auch hier")
            for folder in ("tools/*", "account_service/*", "docs/*", "server_paket/*", "assets/lade*/*.ogv"):  # anders geschrieben als beim Schalter tools/vorschau_im_release.sh, der nur das Spiel meint
                self.assertIn(folder, names[name]["exclude_filter"])


if __name__ == "__main__":
    unittest.main()
