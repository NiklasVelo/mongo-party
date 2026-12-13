#!/usr/bin/env python3
"""Prüft, dass Patchnotes keine Namen von Minispielen oder Mutationen verraten.

Geprüft wird docs/patchnotes/*.md gegen die Titel und Kennungen aus minigames/*/info.tres.
Schon veröffentlichte Versionen (Tag vX.Y.Z bei GitHub) bleiben außen vor.
Aufruf: tools/patchnotes_pruefen.py [DATEI ...]  (nur diese Dateien, auch veröffentlichte)
Ende: 0 = gut, 1 = Name gefunden, 2 = Prüfung nicht möglich.
"""
import os, pathlib, re, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REMOTE = "https://github.com/devjosh8/mongo-party.git"
# Titel, die auch normale Wörter sind: Sie zählen nur in der Schreibweise des Titels
# („Verstecken: …“ ja, „Namen verstecken“ nein). Ohne Eintrag ist Groß/Klein egal.
EVERYDAY = {"Alle gleichzeitig", "Flieger", "Verstecken", "Zu Pferd"}
UMLAUTS = {"ä": "(?:ä|ae)", "ö": "(?:ö|oe)", "ü": "(?:ü|ue)", "ß": "(?:ß|ss)",
           "Ä": "(?:Ä|Ae)", "Ö": "(?:Ö|Oe)", "Ü": "(?:Ü|Ue)"}
SYNONYMS = {"vs": r"(?:vs\.?|versus|gegen)", "and": "(?:and|und|&)"}
GAP = r"['’´ \t _‐-–-]*\n?[ \t]*"  # „Sumo-Ring“, „war's“, „Sumo Ring“ und „Sumoring“


def read_names(root):
    """Alle Namen als Liste (Name, "eines Minispiels" | "einer Mutation", Titel)."""
    names = []
    for path in sorted((root / "minigames").glob("*/info.tres")):
        # Abschnitte: [resource] ist das Minispiel, [sub_resource …] sind seine Mutationen.
        for part in re.split(r"(?m)^(?=\[(?:sub_)?resource\b)", path.read_text(encoding="utf-8")):
            title = re.search(r'(?m)^title = "((?:[^"\\]|\\.)*)"', part)
            if not title:
                continue
            kind = "eines Minispiels" if part.startswith("[resource") else "einer Mutation"
            title = re.sub(r"\\(.)", r"\1", title[1]).strip()
            names.append((title, kind, title))
            # Auch die Kennung verrät etwas (battle_royale). Einzelne Wörter wie
            # „gleichzeitig“ wären nur Fehlalarme.
            key = re.search(r'(?m)^id = "(\w+)"', part)
            if key and "_" in key[1] and title not in EVERYDAY:
                names.append((key[1].replace("_", " "), kind, title))
    return [n for n in names if n[0]]


def name_pattern(name, title):
    words = re.findall(r"[^\W_]+", name)
    parts = []
    for word in words:
        part = SYNONYMS.get(word.lower()) or "".join(UMLAUTS.get(c, re.escape(c)) for c in word)
        if word.endswith("e") and len(words) > 1:
            part += "[nrsm]?"  # „der Heißen Kartoffel“
        parts.append(part)
    # Satzzeichen am Ende des Titels („Kritzel-Raten?“ o. ä.) gehören zum Treffer, falls sie dastehen.
    tail = re.search(r"[^\w\s]+$", name)
    tail = "(?:" + re.escape(tail[0]) + ")?" if tail else ""
    # Ganzes Wort, dahinter höchstens eine Beugung („des Kartrennens“).
    return re.compile(r"(?<![^\W_])" + GAP.join(parts) + r"(?:e?[ns])?" + tail + r"(?![^\W_])",
                      0 if title in EVERYDAY else re.IGNORECASE)


def find_spoilers(text, names, allowed=()):
    """Treffer als Liste (Zeilennummer, gefundenes Wort, Art), je Stelle nur der längste."""
    free = [m.span() for phrase in allowed for m in re.finditer(re.escape(phrase), text)]
    hits = []
    for name, kind, title in names:
        for m in name_pattern(name, title).finditer(text):
            if not any(a <= m.start() and m.end() <= b for a, b in free):
                hits.append((m.start(), m.end(), kind))
    result, end = [], 0
    for start, stop, kind in sorted(hits, key=lambda h: (h[0], -h[1])):
        if start >= end:
            result.append((text.count("\n", 0, start) + 1, " ".join(text[start:stop].split()), kind))
            end = stop
    return result


def read_allowed(root):
    path = root / "docs/patchnotes/ausnahmen.txt"
    lines = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
    return [s.strip() for s in lines if s.strip() and not s.startswith("#")]


def published_versions(root, remote):
    """Versionen mit Tag bei GitHub; ohne Netz die Tags im eigenen Klon."""
    try:
        run = subprocess.run(["git", "ls-remote", "--tags", "--refs", remote, "v*"], cwd=root,
                             capture_output=True, text=True, timeout=60)
        if run.returncode == 0:
            return set(re.findall(r"refs/tags/v(\S+)", run.stdout))
    except subprocess.TimeoutExpired:
        pass
    run = subprocess.run(["git", "tag", "--list", "v*"], cwd=root, capture_output=True, text=True)
    tags = {t[1:] for t in run.stdout.split()}
    if tags:
        print("Hinweis: GitHub nicht erreichbar, es gelten die Tags im eigenen Klon.")
        return tags
    return None


def main(args, root=ROOT, remote=REMOTE):
    names = read_names(root)
    if not names:
        print("FEHLER: keine Namen in minigames/*/info.tres gefunden.")
        return 2
    if args:
        files = [pathlib.Path(a) for a in args]
    else:
        files = sorted((root / "docs/patchnotes").glob("*.md"))
        published = published_versions(root, remote)
        if published is None:
            print("FEHLER: veröffentlichte Versionen nicht zu ermitteln (kein Netz, keine Tags).")
            return 2
        files = [f for f in files if f.stem not in published]
    allowed, found = read_allowed(root), 0
    for path in files:
        shown = path.relative_to(root) if path.is_absolute() and path.is_relative_to(root) else path
        text = path.read_text(encoding="utf-8")
        for line, word, kind in find_spoilers(text, names, allowed):
            found += 1
            message = f"„{word}“ ist der Name {kind}."
            print(f"{shown}, Zeile {line}: {message}\n    {text.splitlines()[line - 1].strip()}")
            if os.environ.get("GITHUB_ACTIONS"):
                print(f"::error file={shown},line={line}::{message} Bitte allgemein schreiben.")
    if found:
        print(f"\n{found} Namen gefunden. Patchnotes sollen keine Überraschung verraten: allgemein schreiben,\n"
              "z. B. „ein neues Minispiel“ oder „neue Mutationen“. Ist nur das normale Wort gemeint, die\n"
              "Wendung in docs/patchnotes/ausnahmen.txt eintragen.")
        return 1
    print(f"OK: {len(files)} Patchnotes geprüft, keine Namen von Minispielen oder Mutationen.")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main(sys.argv[1:]))
