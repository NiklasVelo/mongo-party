#!/usr/bin/env python3
"""Prüft alle Skripte auf Einmal-Partikel, die am Ursprung statt am Zielort aufpuffen.

Hintergrund (Task 2310): `CPUParticles3D.new()` steht von Haus aus auf `emitting = true`. Ein
Partikel mit `one_shot = true`, das erst eingehängt (`add_child`) und danach versetzt wird
(`global_position = …`), löst seinen Stoß schon beim Einhängen am Ursprung aus, also meist in der
Kartenmitte; das spätere `emitting = true` ändert daran nichts mehr. In Verstecken und Sumo kamen
so Rauch, Funken und Spritzer aus der Mitte, während der Klang richtig von der Figur kam.

Erlaubt ist ein Einmal-Partikel nur, wenn es
  - vor dem Einhängen `emitting = false` bekommt (danach versetzen und `emitting = true`), oder
  - schon vor dem Einhängen an seinem Platz steht (`position`/`transform` vor `add_child`).
Wird es in einer Hilfsfunktion nur gebaut (kein `add_child` dort), muss diese `emitting = false` setzen.

Aufruf: python3 tools/partikel_pruefen.py  (Ergebnis 0 = alles gut, 1 = Fundstellen)
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
NEW = re.compile(r"(\w+)\s*:?=\s*(?:CPU|GPU)Particles3D\.new\(\)")
FUNC = re.compile(r"^(?:static\s+)?func\s")


def problems_in(text):
    """Liefert (Zeile, Variable, Grund) für jedes falsch gestartete Einmal-Partikel in text."""
    lines = text.split("\n")
    found = []
    for i, line in enumerate(lines):
        m = NEW.search(line)
        if not m:
            continue
        var = m.group(1)
        body = []
        for j in range(i + 1, len(lines)):
            if FUNC.match(lines[j]):
                break
            body.append((j, lines[j]))

        def first(pattern):
            rx = re.compile(pattern % re.escape(var))
            return next((j for j, s in body if rx.search(s)), None)

        if first(r"\b%s\.one_shot\s*=\s*true") is None:
            continue
        added = first(r"add_child\(\s*%s\s*[,)]")
        stopped = first(r"\b%s\.emitting\s*=\s*false")
        placed = first(r"\b%s\.(?:global_)?(?:position|transform)\s*=")
        if added is None:
            if stopped is None:
                found.append((i + 1, var, "Einmal-Partikel ohne emitting = false gebaut"))
        elif not (stopped is not None and stopped < added) and not (placed is not None and placed < added):
            found.append((i + 1, var, "erst eingehängt, dann versetzt: pufft am Ursprung"))
    return found


def main():
    bad = []
    for path in sorted(ROOT.rglob("*.gd")):
        rel = path.relative_to(ROOT)
        if rel.parts[0].startswith((".", "zz_")) or rel.parts[0] == "build":
            continue
        for line, var, why in problems_in(path.read_text(encoding="utf-8")):
            bad.append(f"{rel}:{line} ({var}): {why}")
    for entry in bad:
        print("FEHLER", entry)
    if bad:
        print("Abhilfe: vor add_child `%s.emitting = false` setzen, nach dem Versetzen `emitting = true`.")
        return 1
    print("Partikel: alle Einmal-Partikel starten am Zielort.")
    return 0


def selftest():
    good = ("func a():\n\tvar p := CPUParticles3D.new()\n\tp.one_shot = true\n\tp.emitting = false\n"
            "\tadd_child(p)\n\tp.global_position = pos\n\tp.emitting = true\n")
    placed = "func b():\n\tvar p := CPUParticles3D.new()\n\tp.one_shot = true\n\tp.position = pos\n\tadd_child(p)\n"
    wrong = "func c():\n\tvar p := CPUParticles3D.new()\n\tp.one_shot = true\n\tadd_child(p)\n\tp.global_position = pos\n"
    factory = "func d() -> CPUParticles3D:\n\tvar p := CPUParticles3D.new()\n\tp.one_shot = true\n\treturn p\n"
    loop = "func e():\n\tvar p := CPUParticles3D.new()\n\tadd_child(p)\n\tp.global_position = pos\n"
    assert problems_in(good) == [] and problems_in(placed) == [] and problems_in(loop) == []
    assert [w for _, _, w in problems_in(wrong)] == ["erst eingehängt, dann versetzt: pufft am Ursprung"]
    assert len(problems_in(factory)) == 1


if __name__ == "__main__":
    selftest()
    sys.exit(main())
