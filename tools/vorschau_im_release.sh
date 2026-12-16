#!/bin/bash
# Schaltet um, ob die Lade-Clips aus assets/ladeclips/*.ogv im exportierten Spiel stecken
# (docs/release.md, „Vorschauvideos vom Server“).
#
#   tools/vorschau_im_release.sh status    zeigt den Stand
#   tools/vorschau_im_release.sh aus       Clips nicht mehr exportieren (Release ~8,5 MB kleiner)
#   tools/vorschau_im_release.sh an        wieder exportieren
#
# Erst „aus“, wenn Joshs Server die Vorschauvideos ausliefert (tools/server_update.sh --install und
# tools/vorschau_veroeffentlichen.sh): Ohne Clip im Spiel und ohne Video vom Server zeigt der
# Ladescreen nur das Menübild. Danach committen; wirksam mit dem nächsten Release.
# Es ändert in export_presets.cfg (anderer Pfad: PRESETS=…) bei allen Presets exclude_filter.
set -euo pipefail
cd "$(dirname "$0")/.."
PRESETS=${PRESETS:-export_presets.cfg}
PATTERN="assets/ladeclips/*.ogv"

state() {
	local all on=0 off=0
	all=$(grep -c '^exclude_filter=' "$PRESETS")
	off=$(grep -c "^exclude_filter=.*${PATTERN//\*/\\*}" "$PRESETS" || true)
	on=$((all - off))
	if [ "$off" = 0 ]; then echo an; elif [ "$on" = 0 ]; then echo aus; else echo gemischt; fi
}

case "${1:-status}" in
	status)
		echo "Lade-Clips im Release: $(state)" ;;
	aus)
		python3 - "$PRESETS" "$PATTERN" << 'PY'
import re, sys
path, pattern = sys.argv[1:]
text = open(path, encoding="utf-8").read()
def add(m):
    items = [i.strip() for i in m.group(1).split(",") if i.strip()]
    if pattern not in items:
        items.append(pattern)
    return 'exclude_filter="%s"' % ", ".join(items)
open(path, "w", encoding="utf-8").write(re.sub(r'^exclude_filter="([^"]*)"', add, text, flags=re.M))
PY
		echo "Lade-Clips im Release: $(state)" ;;
	an)
		python3 - "$PRESETS" "$PATTERN" << 'PY'
import re, sys
path, pattern = sys.argv[1:]
text = open(path, encoding="utf-8").read()
def drop(m):
    items = [i.strip() for i in m.group(1).split(",") if i.strip() and i.strip() != pattern]
    return 'exclude_filter="%s"' % ", ".join(items)
open(path, "w", encoding="utf-8").write(re.sub(r'^exclude_filter="([^"]*)"', drop, text, flags=re.M))
PY
		echo "Lade-Clips im Release: $(state)" ;;
	*)
		sed -n '2,12p' "$0"
		exit 1 ;;
esac
