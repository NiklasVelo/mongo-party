# Panzer-Vorlage

Ein fertiger Panzer zum Wiederverwenden in Minispielen: Modell, Lackierungen, Fahrmodell, Effekte
und das grüne Leuchten „hier einsteigen“. Zuerst gebaut für Kaiju-Alarm
(`minigames/kaiju_alarm/kaiju_alarm.gd`, dort als Beispiel), gedacht für jeden künftigen Panzermodus.
Der Draufsicht-Modus Mongo-Panzer (`minigames/mongo_panzer/`) hat sein eigenes, einfacheres Modell und
nutzt die Vorlage (noch) nicht.

| Datei | Inhalt |
|---|---|
| `minigames/shared/tank/tank_vehicle.tscn` / `.gd` | Der Panzer als Knoten: Modell bauen, fahren, zeigen, Effekte |
| `minigames/shared/tank/tank_drive.gd` | Fahrmodell ohne Szene (Tempo, Lenken, Turm, Rohr), auch für Bots und Tests |
| `minigames/shared/tank/tank_skins.gd` | Lackierungen (Grundfarbe, Tarnflecken, Streifen) |
| `tools/panzer_vorlage_test.tscn` | Test der Vorlage (läuft im Standardlauf von `tools/tests.sh`) |

## Steuerung (Fahrmodell)

- **Gas** vor/zurück mit Schwung: beschleunigt (9 m/s²), bremst kräftig gegen die Fahrtrichtung
  (20 m/s²) und rollt ohne Gas aus (5 m/s²). Höchsttempo 12 m/s vorwärts, 6 m/s rückwärts.
- **Lenken** dreht die Wanne, auch im Stand (1,9 rad/s), bei voller Fahrt träger (1,15 rad/s);
  rückwärts lenkt er wie ein Auto. Das Drehen setzt weich ein und hört weich auf.
- **Turm** dreht unabhängig von der Wanne mit begrenztem Tempo (2,6 rad/s) zum Ziel und hält es, auch
  wenn die Wanne darunter dreht. Das **Rohr** hebt und senkt sich (1,4 rad/s) zwischen −0,12 und 0,5 rad.
- An Wänden bleibt nur das Tempo übrig, das der Körper wirklich geschafft hat (kein „Anlauf“ an der Wand).

Alle Werte sind Variablen von `TankDrive` (`max_forward`, `turn_rate`, `turret_rate`, `pitch_max` …)
und lassen sich je Panzer ändern, z. B. `tank.drive.max_forward = 8.0` für einen schweren Panzer.
Winkel wie bei `PlayerAvatar.facing`: 0 = Blick nach −Z, positiv = nach links.

## So benutzt man sie

```gdscript
const TankScene := preload("res://minigames/shared/tank/tank_vehicle.tscn")
const TankVehicle := preload("res://minigames/shared/tank/tank_vehicle.gd")

var tank: TankVehicle = TankScene.instantiate()
tank.build(NetworkManager.get_player_color(id), "wald")   # Spielerfarbe, Lackierung
avatar.add_child(tank)                                     # z. B. an die Spielfigur
tank.add_engine_sound()                                    # Motor, wird mit dem Tempo höher
```

**Eigener Panzer** (der Rechner des Fahrers fährt selbst, wie Laufen client-autoritativ):

```gdscript
avatar.set_physics_process(false)                     # die Figur läuft nicht selbst
avatar.add_child(TankVehicle.make_collision_shape())   # Wanne als Kollision (Name „TankHull“)
# im _physics_process:
tank.drive.hull_yaw = avatar.facing
tank.drive_body(avatar, delta, gas, lenken, ziel_yaw, ziel_pitch)  # Gas/Lenken -1..1
avatar.facing = tank.drive.hull_yaw                   # AvatarSync schickt Position und Richtung
```

Gas und Lenken kommen aus `move_forward`/`move_back` und `move_left`/`move_right`, das Ziel z. B. aus
dem Kamerablick (`Rules.aim_angles(tank.muzzle_position(), punkt)`). Beim Aussteigen den Knoten
„TankHull“ wieder entfernen und die Physik der Figur einschalten.

**Fremde Panzer:** Position und Richtung kommen über `AvatarSync`. Turm und Rohr meldet der Fahrer
etwa 10-mal je Sekunde (in Kaiju-Alarm `_rpc_pose`, unzuverlässig, nur Optik); beim Empfänger
`tank.set_aim(turm_relativ, rohr)`.

**Jeden Frame** bei allen Panzern `tank.rotation.y = avatar.facing` und `tank.animate(delta)`:
Ketten, Laufrollen, Schaukeln (Nicken beim Anfahren/Bremsen, Neigen in Kurven) und Motorton ergeben
sich aus der Bewegung des Knotens, wirken also bei eigenen und fremden Panzern gleich.

Weitere Bausteine:

- `tank.fire_fx()`: Rückstoß des Rohrs und Mündungsfeuer; `tank.muzzle_position()` für Leuchtspuren.
- `tank.drive.barrel_direction()`, `tank.drive.turret_world_yaw()`: wohin der Schuss geht (zeigen,
  z. B. als zweites Zielzeichen; in Kaiju-Alarm ein grüner Kreis).
- `tank.drive.aimed_at(yaw, pitch)`: zeigt das Rohr schon dorthin? (Bots schießen erst dann.)
- `tank.seat_position()`: Platz der Figur in der Luke (dreht mit dem Turm).
- `TankDrive.input_towards(hull_yaw, richtung)`: Gas und Lenkung für Bots (liegt das Ziel hinten,
  dreht er auf der Stelle).
- `tank.set_highlight(true)` bzw. `TankVehicle.highlight(knoten, true)` für **jedes** Modell: grünes,
  pulsierendes Leuchten (`TankVehicle.pulse_glow(zeit)` einmal je Frame). Nutzt nur die vorgewärmte
  Variante „unshaded + durchsichtig“ aus `core/shader_warmup.gd`.

## Lackierungen

`tank_skins.gd`: `standard` (Oliv), `wald`, `wueste`, `winter`, `nacht`, `tiger` (Streifen) und
`player` (ganz in Spielerfarbe). Die Spielerfarbe trägt jeder Panzer zusätzlich als Streifen am Turm.
Die Flecken liegen je Lackierung immer gleich (feste Saat), also auf allen Rechnern.

- `tank.set_skin(id)` lackiert um (baut das Modell neu, Turm und Rohr bleiben stehen).
- `TankSkins.next(id)` zum Durchschalten, `TankSkins.default_for(spieler_id)` für eine feste
  Lackierung je Spieler, `TankSkins.sanitize(id)` macht Unbekanntes zu `standard`.
- Neue Lackierung: einen Eintrag in `SKINS` und `IDS` ergänzen (Name, Grundfarbe, Fleckenfarben,
  Muster `""`, `"spots"` oder `"stripes"`).

Lackierungen sind (noch) **keine Kosmetik** mit Freischaltung: Dafür bräuchte `core/cosmetics/` einen
eigenen Platz „tank“ wie „kart“ und „plane“ (siehe [`kosmetik.md`](kosmetik.md)).

## Material und Leistung

Alle Material-Varianten entstehen beim Bauen; im Spiel ändern sich nur Werte (Farbe des Leuchtens,
Sichtbarkeit des Mündungsfeuers). Ein Panzer hat je nach Lackierung 60 bis 90 Teile; für viele Panzer gleichzeitig (mehr
als etwa 20) lohnt sich ein schlichteres Modell.
