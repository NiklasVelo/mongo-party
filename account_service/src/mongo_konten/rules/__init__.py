"""Spielregeln für Fortschritt, nach Python übertragen aus dem Spiel (eine Quelle der Daten):

- Kosmetik-Bedingungen: assets/kosmetik/*.json (wie core/cosmetics/cosmetic.gd)
- Zählen und Freischalten: wie core/cosmetics/cosmetic_stats.gd
- Battle Pass: Zahlen und Belohnungen aus assets/battle_pass.json, Rechnung wie core/battle_pass/battle_pass.gd

Ändert sich dort eine Regel, muss sie hier mitziehen; tests/test_rules.py prüft dieselben Fälle wie
tools/kosmetik_test.gd und tools/battle_pass_test.gd.
"""
