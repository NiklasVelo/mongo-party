extends Resource
## Ein Zierteil eines Helden (Helm, Handschuh, Schwert, Umhang …): ein einfacher Körper, der an
## einem Teil der Spielfigur hängt. Steht als Unterressource in heroes/<id>.tres.
## Nur Optik, ohne Kollision. Anleitung: docs/mongo_fighters.md.

enum Shape { BOX, SPHERE, CYLINDER, CONE }

@export var shape: Shape = Shape.BOX
## Woran das Teil hängt: head, torso, arm_l, arm_r, leg_l, leg_r oder root (die ganze Figur).
## Arme und Beine drehen sich am Gelenk (Schulter bzw. Hüfte); die Hand liegt bei y = -0.57.
@export var attach := "head"
## Maße (BOX: Breite, Höhe, Tiefe; SPHERE/CYLINDER/CONE: x = Durchmesser, y = Höhe).
@export var size := Vector3(0.3, 0.3, 0.3)
## Lage relativ zum Teil der Figur (vorn ist -z) und Drehung in Grad.
@export var offset := Vector3.ZERO
@export var rotation_deg := Vector3.ZERO
@export var color := Color.WHITE
## Statt color die Spielerfarbe nehmen (mit tint aufgehellt bzw. abgedunkelt, -1..1).
@export var player_color := false
@export_range(-1.0, 1.0) var tint := 0.0
## Leuchten (0 = aus, über 1 glüht es im Glow).
@export var glow := 0.0
