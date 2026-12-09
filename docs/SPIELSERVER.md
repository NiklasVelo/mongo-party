# Spielserver

Wie man den Server einrichtet und als Dienst startet, steht im [README](../README.md) unter
„Server deployen“. Hier steht, wie du ihn nach einem Release aktualisierst und absicherst.

## Nach einem Release aktualisieren

Server und Spieler brauchen denselben Stand. `tools/release.sh` hat die Serverdatei schon gebaut
(Linux-Version). `user@server` und die Versionsnummer anpassen:

```bash
scp build/release/1.0.0/linux/MongoParty.x86_64 user@server:/tmp/
ssh -t user@server 'sudo install -m 755 /tmp/MongoParty.x86_64 /opt/mongo-party/ && sudo systemctl restart mongo-party && systemctl status mongo-party --no-pager'
```

Die Adresse des Servers (IP oder Domain) sagst du deinen Mitspielern. Sie tragen sie im Launcher
unter „Spielserver“ ein.

Passen alte Clients nach einer Änderung an den Netzwerkaufrufen nicht mehr, erhöhe
`PROTOCOL_VERSION` in `core/network_manager.gd`. Der Server weist sie dann mit einer Meldung ab.

## Absichern (empfohlen)

**Dienst einsperren.** Der Spielserver braucht nur das Netz. Mit
`sudo systemctl edit mongo-party` diesen Block eintragen, danach
`sudo systemctl restart mongo-party`:

```ini
[Service]
StateDirectory=mongo-party
Environment=HOME=/var/lib/mongo-party XDG_DATA_HOME=/var/lib/mongo-party
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictSUIDSGID=yes
CapabilityBoundingSet=
MemoryMax=1G
```

Startet der Dienst danach nicht: `journalctl -u mongo-party -n 50` ansehen, mit
`sudo systemctl revert mongo-party` zurücknehmen (entfernt nur diesen Block, wenn die
Dienst-Datei wie im README unter `/etc/systemd/system/` liegt).

**Firewall.** Nur SSH und das Spiel hereinlassen:

```bash
sudo ufw allow OpenSSH
sudo ufw allow 7777/udp
sudo ufw enable
```

Läuft SSH nicht auf Port 22, vorher diesen Port freigeben, sonst sperrst du dich aus.

**Automatische Sicherheitsupdates:** `sudo apt install unattended-upgrades`
