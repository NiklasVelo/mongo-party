# Running your own Mongo Party server

Deutsch: [`server-hosten.md`](server-hosten.md)

On your own server you play with your friends whenever you like. You don't need any experience, just about half an hour.
Good to know: rounds on your own servers don't count towards coins, Battle Pass, progress or the central records.

## Which way suits you?

| You want to … | Then |
|---|---|
| play with friends now and then | **host in the game**: click “Host (local test)” in the main menu. The server runs as long as your game is open. |
| have a server that runs without your game, maybe on another computer | use the **server package**, starting with step 1 |

Either way your friends must be able to reach you over the internet: [open the port](#4-open-the-port). You don't need that within the same home network.

**Think about this first:** anyone who joins learns the server's internet address. If it runs at your home, that's yours. Only give it to people you
trust, or rent a small server.

## 1. Get the package

There is a package for Windows (`MongoParty-Server-…-windows.zip`) and one for Linux (`MongoParty-Server-…-linux.zip`), both for 64-bit PCs (x86_64).

> **Right now:** the packages aren't part of the GitHub releases yet. You get them from us or build them yourself
> ([below](#build-the-package-yourself)).

**The version must match your friends' version exactly.** It's in the name of the package, and in the game at the bottom right of the main menu.

Unpack the zip file into a folder of its own. Don't start it from inside the zip file, and on Windows don't put it in `C:\Program Files`: the package
isn't allowed to write there.

## 2. Start

- **Windows:** double-click `start-server.bat`. If the Windows firewall asks, allow access. If Windows warns about an unknown program, that's
  because it isn't signed.
- **Linux:** run `./start-server.sh` in the package folder

The first start creates `server-settings.cfg`, your settings file. The server is running when you see this (the log is in German):

```
[Server] Dedizierter Server läuft auf Port 7777 (max. 12 Spieler, Version …)
```

**Try it:** start the game on the same computer, enter `127.0.0.1` and port `7777` and click “Join”.

**Stop:** on Windows, double-click `stop-server.bat`. On Linux, press `Ctrl+C`. That way the server says goodbye and closes the port on the router.
If you just close the window, an automatically opened port stays open for up to an hour.

## 3. Settings

Open `server-settings.cfg` with a text editor (Windows: right-click, “Open with”, “Notepad”). Each line reads `name = value`. Restart the server afterwards.

| Setting | Meaning |
|---|---|
| `port` | port (UDP), 1024 to 65535, normally 7777 |
| `max_players` | maximum number of players, 2 to 12 |
| `upnp` | `on`: open the port on your router automatically. Default `off` |
| `language` | server language for games with words: `de` or `en` |
| `key_file` | file with your key, see step 5 |
| `name`, `access`, `password`, `guests` | only with a key, see step 5 |

If something is wrong, the server doesn't start and tells you the line.

## 4. Open the port

By default your router lets nobody in from outside. It needs a rule for **port 7777, protocol UDP**, pointing to the computer with the server.

**Automatically (UPnP):** set `upnp = on` in the settings file. If you host in the game, turn on “Open port on the router when hosting (UPnP)” in the main menu.
After a few seconds the server log or the lobby tells you whether it worked. Many routers have UPnP switched off. With UPnP, any program on the
device can open ports. If you don't want that, do it by hand.

**By hand:**
1. Open your router's settings in the browser. The address is often printed on the bottom of the router, e.g. `192.168.1.1`.
2. Look for “Port forwarding”, “Virtual server” or “NAT”.
3. Add a rule: protocol **UDP**, external and internal port **7777**, target is the computer with the server.

**Rented server:** there is no router. Open the port in the firewall, on Linux for example with `sudo ufw allow 7777/udp`, and in your provider's firewall if
there is one.

**Still not working?** Some connections (often fiber, cable and mobile) have no public IPv4 address of their own, this is called “DS-Lite” or “CGNAT”.
To check, compare the internet address your router shows with the one a “what is my IP” website shows. If the IPv4 addresses differ, port forwarding won't help.
Ask your provider for your own IPv4 address, rent a server, or use “Private game …” in the main menu if you can see that button: it runs on our server.

Your friends enter your **internet address** and the port in the main menu. On most home connections the address changes from time to time.

## 5. Name, access and key

Without a key your server has no name, isn't in any list, and anyone with the address can join. With a key it belongs to your account: you decide who may
join, and you can kick and ban players.

> This only works if the main menu shows the **“Server list …”** button. If it's missing, the server list isn't switched on yet. Then leave
> `key_file`, `name`, `access`, `password` and `guests` empty.

1. In the game: “Server list …”, tab “My Server”, enter a name, “Create server”.
2. “Key …”, then “Copy key”.
3. Create a text file `server-key.txt` in the package folder, paste the key and save. Nothing else may be in the file.
4. In `server-settings.cfg`: `key_file = server-key.txt`, then restart the server.

**The key is secret.** Whoever has it can pretend to be your server. If it got into the wrong hands: “Renew” in the same window and enter the new one.

### Choose the access

| `access` | Who can join? |
|---|---|
| `public` | anyone with an account, the server is in the list. With `guests = on` also players without an account; they can't be banned |
| `password` | only with the password or an invite code, shown with a lock in the list |
| `invite` | only with an invite code, not in the list. You create codes in the game under “My Server”, “Invites …” |

You can always join with your own account. If you leave `name`, `access`, `password` and `guests` empty, what you set in the game under “My Server” applies. If the file
contains something, that applies from every start. The password is stored in the file in readable form, so don't reuse one of your passwords. The server
never writes the password or the key to the log.

“My Server” also shows whether your server is **reachable from outside**. Our service checks that at most once a minute, so right after the start it can lag behind.

## 6. Update

When a new version of the game comes out, your server needs it too, otherwise nobody can join.

1. Stop the server.
2. Unpack the new package into a new folder.
3. Copy `server-settings.cfg` and `server-key.txt` from the old folder into it.
4. Start the new server. If everything works, you can delete the old folder.

Your records are kept, they aren't stored in the package folder.

## 7. Back up your records

A server with a key keeps its own list of records. It's in a file called `rekorde_server_….json` on the computer with the server:

- Windows: `%APPDATA%\Godot\app_userdata\Mongo Party` (type this into the Explorer address bar)
- Linux: `~/.local/share/godot/app_userdata/Mongo Party`

The log shows the exact path in the line “Eigene Rekordliste dieses Servers”. **Back up:** copy the file. **Restore or move:** stop the server, put the file into the
same folder on the (new) computer, start the server.

## 8. Run it permanently (Linux)

To start the server automatically when the computer boots, for example with the package in `/opt/mongo-server` and a user of its own:

```bash
sudo useradd --system --create-home --home-dir /var/lib/mongo-server mongoserver
sudo chown -R mongoserver /opt/mongo-server
```

`/etc/systemd/system/mongo-server.service`:

```ini
[Unit]
Description=Mongo Party Server
Wants=network-online.target
After=network-online.target

[Service]
User=mongoserver
ExecStart=/opt/mongo-server/start-server.sh
KillMode=mixed
TimeoutStopSec=25
Restart=on-failure
RestartSec=10
RestartPreventExitStatus=1

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now mongo-server
journalctl -u mongo-server -f      # show the log, leave with Ctrl+C
```

## Common problems

| Message or problem | Solution |
|---|---|
| “Line …” at start | Something is wrong in that line of `server-settings.cfg`, the message says what. |
| “Couldn't start the server (port … already in use?)” | Is a server already running, or are you hosting in the game? Stop it or use a different `port`. |
| “Different game versions” when joining | Server and game need the same version, see [Update](#6-update). |
| Timeout when joining | Port not open, wrong address or firewall. If `127.0.0.1` works on the server computer itself, look at [step 4](#4-open-the-port). |
| Friends can join, but you can't use your own internet address | Some routers can't do that. Use `127.0.0.1` or the computer's address in your home network. |
| “No router with UPnP found” | Turn on UPnP on the router or open the port by hand. |
| “Port … is already forwarded to another device” | Delete the old rule on the router or use a different `port`. |
| “Your router has no public IPv4 address of its own” | See “Still not working?” in [step 4](#4-open-the-port). |
| “The account service doesn't accept the key” | It was renewed or revoked. Paste the new key from the game into `server-key.txt`. |
| “Konto-Dienst nicht erreichbar” (account service can't be reached) | The server tries again every 30 seconds. Until then nobody can join. Is the computer online? |
| “The server is full” | Raise `max_players`, more than 12 isn't possible. |

## Build the package yourself

If you know your way around source code: get Godot 4.7.2 with its export templates, check out the release your friends play (the tag is named like the version, e.g. `v3.7.0`) and run

```bash
tools/server_paket.sh          # the packages are in build/server/out afterwards
```

A package built without a release tag has a developer version like `3.7.0-dev` and only works with games built the same way. How the server works inside is described in
[`serverliste.md`](serverliste.md) (German).
