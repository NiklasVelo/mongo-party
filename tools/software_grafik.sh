#!/bin/bash
# Richtet ohne root eine Software-Grafikkarte samt unsichtbarem Bildschirm ein (Debian 12, z. B.
# ein Server ohne Grafik), damit tools/modus_bild.sh echte Bilder rechnen kann: Mesa lavapipe
# aus bookworm-backports (das Mesa 22 aus bookworm stürzt mit Godot ab) und Xvfb, beides nur
# ausgepackt, nicht installiert.
# Aufruf:  tools/software_grafik.sh ORDNER [BILDSCHIRMNUMMER]
# Danach:  GL=ORDNER/gl.sh tools/modus_bild.sh …   Aufräumen: kill $(cat ORDNER/xvfb.pid); rm -r ORDNER
set -e
D=$(realpath -m "$1"); N=${2:-95}; L=usr/lib/x86_64-linux-gnu
mkdir -p "$D"/{deb,root,xkb,apt/lists/partial,apt/cache/archives/partial}
K="[signed-by=/usr/share/keyrings/debian-archive-keyring.gpg] http://deb.debian.org/debian"
printf 'deb %s bookworm-backports main\ndeb %s bookworm main\n' "$K" "$K" > "$D/apt/sources.list"
apt="-o Dir::Etc::sourcelist=$D/apt/sources.list -o Dir::Etc::sourceparts=- -o Dir::State::lists=$D/apt/lists -o Dir::Cache=$D/apt/cache"
apt-get $apt -qq update
# Die Simulation (-s) liefert nur die Liste der fehlenden Pakete
list=$(apt-get $apt -t bookworm-backports install -s --no-install-recommends xvfb xkb-data x11-xkb-utils \
	mesa-vulkan-drivers libvulkan1 libgl1 libegl1 libxcursor1 libxinerama1 libxrandr2 libxi6 libxrender1 \
	libxkbcommon0 libxkbcommon-x11-0 libfontconfig1 webp | awk '/^Inst/{print $2}')
(cd "$D/deb" && apt-get $apt -qq -t bookworm-backports download $list)
for d in "$D"/deb/*.deb; do dpkg-deb -x "$d" "$D/root"; done
icd=$(ls "$D"/root/usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
sed -E "s#\"library_path\": \"([^\"]*/)?#\"library_path\": \"$D/root/$L/#" "$icd" > "$D/lvp.json"
cat > "$D/gl.sh" <<X
export LD_LIBRARY_PATH=$D/root/$L VK_ICD_FILENAMES=$D/lvp.json VK_DRIVER_FILES=$D/lvp.json DISPLAY=:$N
X
# Xvfb sucht xkbcomp fest in /usr/bin: in der Kopie zeigt der Pfad auf einen gleich langen Ersatz
ln -sfn "$D/xkb" "/tmp/x$N"
printf '#!/bin/sh\nLD_LIBRARY_PATH=%s exec %s "$@"\n' "$D/root/$L" "$D/root/usr/bin/xkbcomp" > "$D/xkb/xkbcomp"
python3 - "$D" "/tmp/x$N" <<'X'
import sys
folder, path = sys.argv[1], sys.argv[2].encode()
data = open(folder + "/root/usr/bin/Xvfb", "rb").read()
assert data.count(b"/usr/bin\0") == 1 and len(path) == 8, "Bildschirmnummer muss zweistellig sein"
open(folder + "/Xvfb", "wb").write(data.replace(b"/usr/bin\0", path + b"\0"))
X
chmod +x "$D/Xvfb" "$D/xkb/xkbcomp"
LD_LIBRARY_PATH=$D/root/$L setsid nohup "$D/Xvfb" ":$N" -screen 0 1280x720x24 -nolisten tcp > "$D/xvfb.log" 2>&1 &
echo $! > "$D/xvfb.pid"
sleep 2
kill -0 "$(cat "$D/xvfb.pid")" || { cat "$D/xvfb.log"; exit 1; }
echo "Bereit: GL=$D/gl.sh tools/modus_bild.sh …"
