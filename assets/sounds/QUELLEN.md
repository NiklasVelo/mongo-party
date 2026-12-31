# Soundeffekte: Quellen

Alle Aufnahmen sind CC0 oder gemeinfrei, außer `jubel` (CC BY 4.0) und `reifen` (CC BY 3.0): Da ist die Namensnennung nötig. `sieg` ist Joshs eigene Komposition.
Zugeschnitten, im Pegel angeglichen und als OGG gespeichert.

| Datei | Quelle |
|---|---|
| `gewehr_1`, `gewehr_2`, `revolver_1`, `revolver_2`, `mg_schuss` | The Free Firearm Sound Library (Tikka T3, Mosin Nagant, Smith & Wesson 642, PPSh), CC0, https://opengameart.org/content/the-free-firearm-sound-library (bei `gewehr_*` die Stille vor dem Knall abgeschnitten) |
| `lampe_*`, `kritzel_*` und alle weiteren, die in `tools/sounds_erzeugen.py` stehen | selbst erzeugt mit `tools/sounds_erzeugen.py` |
| `sieg` | von Josh für Mongo Party komponiert (MP3, unverändert) |
| `zoom` | selbst erzeugt (per Code) |
| `tung_trommel`, `tung_schlag`, `tung_wurf` | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg) |
| `demon_shot` (Emote „Demon Shot“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): Glas-Ping, zwei Schlucke, Glas weg, Stichflamme mit Knistern und tiefes Grollen; eigene Synthese, keine fremde Aufnahme |
| `bengalo` (Emote „Bengalo“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): Kappe abreißen, Zünden mit Fauchen, grelles Zischen mit Knistern, Ausstottern; eigene Synthese, keine fremde Aufnahme |
| `todesklang` | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): kurzes, tiefer werdendes „Uff“ aus Stimmbandimpulsen und zwei Vokalformanten; eigene Synthese, keine fremde Aufnahme |
| `repetieren` | Gun reload sounds, CC0, https://opengameart.org/content/gun-reload-sounds |
| `kar98k_schuss` (Schuss des Kar98k der Sniper-Modi) | „Mauser 98k Shooting“ von Walking.With.Microphones, CC0, https://freesound.org/people/Walking.With.Microphones/sounds/802675/ (Mauser 98k mit Platzpatronen); ab dem Knall 1,7 s, ausgeblendet, Pegel wie `gewehr_1`, WAV, geschnitten mit `tools/kar98k_sounds.gd` |
| `kammer_auf`, `kammer_zu` (Kar98k der Sniper-Modi) | „Mauser 98k - bolt-action mechanism sound“ von Walking.With.Microphones, CC0, https://freesound.org/people/Walking.With.Microphones/sounds/802673/; Kammerstängel hoch und Kammer zurück bzw. Kammer vor und Kammerstängel runter, Pausen dazwischen herausgeschnitten (je knapp 0,3 s wie im Spiel), WAV, `tools/kar98k_sounds.gd` |
| `patrone` (Kar98k der Sniper-Modi) | „Loading8mmMauserSingley.wav“ von shelbyshark, CC0, https://freesound.org/people/shelbyshark/sounds/505201/ (8-mm-Mauser einzeln geladen); ein Klick einer Patrone ins Magazin, WAV, `tools/kar98k_sounds.gd` |
| `huelse` (Kar98k der Sniper-Modi) | „Brass bullet shell casing drop onto concrete, multiple takes“ von GrayJoy, CC0, https://freesound.org/people/GrayJoy/sounds/210102/; ein Fall mit Nachspringen, WAV, `tools/kar98k_sounds.gd` |
| `explosion` | Chunky Explosion von Joth, CC0, https://opengameart.org/content/chunky-explosion |
| `kart_leerlauf`, `kart_gas` | Jawa 350 motorbike exhaust sound von Viktor Khodyeyev, gemeinfrei, https://commons.wikimedia.org/wiki/File:Jawa350_motorbike_exhaust_sound.ogg |
| `kart_crash` | Crash / Collision von qubodup, CC0, https://opengameart.org/content/crash-collision |
| `reifen` | Car tire squeal skid loop von Tom Haigh (audible-edge), Schleife von qubodup, **CC BY 3.0** (https://creativecommons.org/licenses/by/3.0/), Pegel angepasst, https://opengameart.org/content/car-tire-squeal-skid-loop |
| `propeller` | Propeller plane and birds singing von ezwa, gemeinfrei, https://commons.wikimedia.org/wiki/File:Propeller_plane_and_birds_singing.ogg |
| `zuendschnur` | Simple fuse sound von themightyglider, CC0, https://opengameart.org/content/simple-fuse-sound |
| `schritt_*` (auch `schritt_dumpf_*`, gefiltert) | Fantozzi's Footsteps (Stone), CC0, https://opengameart.org/content/fantozzis-footsteps-grasssand-stone |
| `jubel` | „Strong cheering - I“ aus Free Crowd Cheering Sounds von Gregor Quendel (www.gregorquendel.com), **CC BY 4.0** (https://creativecommons.org/licenses/by/4.0/), gekürzt, https://opengameart.org/content/free-crowd-cheering-sounds |
| `flak_schuss` | The Free Firearm Sound Library (M1917, ein Schuss mit Nachhall), CC0, https://opengameart.org/content/the-free-firearm-sound-library; tiefer gestimmt, mit selbst erzeugtem Druckstoß unterlegt |
| `sirene` | Alarmsignal „Ogłoszenie alarmu“ des polnischen Innenministeriums (Ministerstwo Spraw Wewnętrznych i Administracji), gemeinfrei, https://commons.wikimedia.org/wiki/File:01a_rodzaje_sygnalow_alarmowych.wav; erste 19 s, ausgeblendet, Pegel angeglichen |
| `pissen` | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg, Schleife): gefiltertes Rauschen plus Blasen und Tropfen; eigene Synthese, keine fremde Aufnahme, nichts heruntergeladen |
| `mondschein` (Emote „Klavier“) | Beethoven, Sonate op. 27 Nr. 2 („Mondscheinsonate“), 3. Satz, Takt 1 bis 4 mit Schlussakkord (Noten gemeinfrei), mit `tools/mondschein_ton.gd` gesetzt aus 21 einzelnen Klaviertönen (Steinway & Sons, Modell B) des Pakets „Grand Piano Mezzo-forte“ von feelander, alle CC0, https://freesound.org/people/feelander/packs/17718/; Seite je Ton: https://freesound.org/people/feelander/sounds/KENNUNG/ mit den Kennungen C2 316081, Db2 316034, Ab2 316013, C3 316080, Db3 316035, Ab3 316012, C4 316083, Db4 316036, Eb4 316050, E4 316053, Ab4 316062, C5 316082, Db5 316054, Eb5 316070, E5 316058, Ab5 316061, C6 316085, Db6 316056, Eb6 316051, E6 316016, Ab6 316060; WAV |
| `haufen` (Emote „Haufen“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): knatterndes Pupsen aus einem gefilterten Impulszug, dann ein weiches „Plopp“; eigene Synthese, keine fremde Aufnahme |
| `feuerzeug` (Emote „Rauchen“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): Reibrad mit Funken-Knacksern, dann ein weiches „Wuff“ und leises Gasrauschen; eigene Synthese, keine fremde Aufnahme, nichts heruntergeladen |
| `tanzbeat` (Emote „Tanzen“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): Bassdrum, Klatschen, Hi-Hat und ein Rauschen zur Drehung; nur Rhythmus, eigene Synthese, keine fremde Aufnahme und keine fremde Melodie |
| `tropfen` (Emote „Weinen“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): ein kurzes, ansteigendes „Plipp“ und ein leiseres dahinter; eigene Synthese, keine fremde Aufnahme |
| `scharren` (Emote „Wurm“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): gedämpftes, an- und abschwellendes Rauschen mit Körnung; eigene Synthese, keine fremde Aufnahme |
| `plopp`, `wusch` (Emote „Kopfkreisel“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): ein hohler Korkenknall mit ansteigendem Ton und ein an- und abschwellendes Rauschen; eigene Synthese, keine fremde Aufnahme |
| `oink_1` bis `oink_3` (Emote „Oink“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): raue Stimme aus einem Impulszug mit Schnauben, durch drei wandernde Resonanzen geformt, in drei leicht verschiedenen Tonhöhen; eigene Synthese, keine fremde Aufnahme, nichts heruntergeladen |
| `fahrradklingel` („Brückenbauer“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): zweimal schnelle Klöppelschläge auf eine helle Glocke; eigene Synthese, keine fremde Aufnahme, nichts heruntergeladen |
| `sand_rieseln` („Sand Run“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): dumpfer Ruck, dann körniges, leiser werdendes Rauschen; eigene Synthese, keine fremde Aufnahme, nichts heruntergeladen |
| `sprung_bereit`, `sprung_gesperrt` („Sand Run“) | selbst erzeugt mit `tools/sounds_erzeugen.py` (WAV, ohne ffmpeg): zwei kurze helle Glockentöne nach oben und ein dumpfer, absackender Ton; eigene Synthese, keine fremde Aufnahme, nichts heruntergeladen |
| `ubahn_fahrt` (U-Bahn in „Mongo Royale“) | „subway train ride“ von mycompasstv, CC0, https://freesound.org/people/mycompasstv/sounds/474747/ (Fahrt in der U-Bahn von Toronto, im Wagen); 8,5 s als Schleife, WAV, geschnitten mit `tools/ubahn_sounds.gd` |
| `ubahn_grollen` (U-Bahn) | „md9trk4.AIF“ von alienistcog, CC0, https://freesound.org/people/alienistcog/sounds/124011/ (Zug fährt in eine Haltestelle ein); 5,3 s tiefes Grollen als Schleife, WAV, `tools/ubahn_sounds.gd` |
| `ubahn_bremse` (U-Bahn) | „Subway Station Amb 02.wav“ von swelltoe77, CC0, https://freesound.org/people/swelltoe77/sounds/160540/ (unterirdische Haltestelle); nur das Quietschen der Bremsen, verlängert, WAV, `tools/ubahn_sounds.gd` |
| `ubahn_tuer_auf` (U-Bahn) | „metro_open_doors.wav“ von Flylab, CC0, https://freesound.org/people/Flylab/sounds/121878/; nur das Öffnen der Türen, WAV, `tools/ubahn_sounds.gd` |
| `ubahn_tuer_zu` (U-Bahn) | „train doors open and steps“ von e.zeta, CC0, https://freesound.org/people/e.zeta/sounds/825946/ (Türen eines New Yorker Zuges), davor drei selbst erzeugte Warntöne, WAV, `tools/ubahn_sounds.gd` |
| `ubahn_gong` (U-Bahn) | „Subway Station Chime“ von plasterbrain, CC0, https://freesound.org/people/plasterbrain/sounds/419491/, gekürzt, WAV, `tools/ubahn_sounds.gd` |
