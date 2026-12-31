extends Node
## Gibt den Port des eigenen Servers per UPnP im Router frei (Knoten NetworkManager/PortForward, docs/server-hosten.md).
## Ab Werk aus: Settings.upnp beim Hosten im Spiel, „upnp = on“ in der Einstellungsdatei des Serverpakets.
##
## Der Router antwortet erst nach Sekunden oder gar nicht, deshalb läuft alles in einem eigenen Thread. Beim Beenden wird die
## Freigabe zurückgegeben. Stürzt das Spiel ab, läuft sie nach LEASE Sekunden von selbst aus; bis dahin wird sie erneuert.

signal changed

enum State { OFF, WORKING, OPEN, FAILED }
enum Problem { NONE, NO_ROUTER, REFUSED, TAKEN, NO_PUBLIC_ADDRESS }

const DESCRIPTION := "Mongo Party"
const PROTOCOL := "UDP"
const DISCOVER_MSEC := 3000
const LEASE := 3600
## So lange darf das Zumachen des Spiels auf den Router warten.
const EXIT_MSEC := 10000

var state := State.OFF
var problem := Problem.NONE
var port := 0
## Internet-Adresse laut Router, "" = sagt er nicht. Nur fürs Log eines eigenen Servers, nie ins Bild (Streams).
var address := ""
## Der Router kennt keine Frist: Nach einem Absturz bleibt die Freigabe stehen.
var permanent := false

## Tests stellen hier einen nachgestellten Router hin.
var make_router: Callable = func() -> Object: return UPNP.new()
var renew_msec := LEASE * 1000 / 2
var lease_msec := LEASE * 1000
var exit_msec := EXIT_MSEC
## Ein Gerät im Heimnetz, das seine Antwort endlos hinauszögert, lässt sich nicht abbrechen. Dann lieber hart beenden als hängen.
var give_up: Callable = func() -> void: OS.kill(OS.get_process_id())
var _job: Job = null
var _next_port := 0


## Läuft im eigenen Thread; spricht allein mit dem Router und kennt den Knoten nur für die Antwort.
class Job extends RefCounted:
	var thread := Thread.new()
	var port := 0
	var renew_msec := 0
	var lease_msec := 0
	var _stop := Semaphore.new()
	var _stopping := false

	func stop() -> void:
		_stop.post()

	func _wants_stop() -> bool:
		_stopping = _stopping or _stop.try_wait()
		return _stopping

	## report(problem, address, permanent)
	func run(router: Object, report: Callable, finished: Callable) -> void:
		var lease := LEASE
		var mapped := false
		var problem := Problem.NONE
		var found: bool = router.discover(DISCOVER_MSEC, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS
		var gateway: Object = router.get_gateway() if found else null
		if not _wants_stop():
			if gateway == null or not gateway.is_valid_gateway():
				problem = _why_no_gateway(router)
			elif not is_local_url(gateway.igd_control_url):
				problem = Problem.NO_ROUTER
			else:
				var code: int = router.add_port_mapping(port, port, DESCRIPTION, PROTOCOL, lease)
				if code in [UPNP.UPNP_RESULT_ONLY_PERMANENT_LEASE_SUPPORTED, UPNP.UPNP_RESULT_INVALID_ARGS]:
					lease = 0
					code = router.add_port_mapping(port, port, DESCRIPTION, PROTOCOL, lease)
				mapped = code == UPNP.UPNP_RESULT_SUCCESS
				problem = _problem(code)
			var outside: String = router.query_external_address() if mapped else ""
			if not outside.is_valid_ip_address():
				outside = "" # kommt vom Router und steht sonst ungeprüft im Log
			if outside != "" and not _is_public(outside):
				problem = Problem.NO_PUBLIC_ADDRESS
			report.call_deferred(self, problem, outside, mapped and lease == 0)
			var confirmed := Time.get_ticks_msec()
			var taken := false
			var renew_at := confirmed + renew_msec
			while mapped and not _wants_stop():
				OS.delay_msec(50)
				if lease > 0 and Time.get_ticks_msec() >= renew_at:
					renew_at = Time.get_ticks_msec() + renew_msec
					var again := _problem(router.add_port_mapping(port, port, DESCRIPTION, PROTOCOL, lease))
					taken = again == Problem.TAKEN
					if again == Problem.NONE:
						confirmed = Time.get_ticks_msec()
					if problem != Problem.NO_PUBLIC_ADDRESS: # daran ändert das Erneuern nichts
						report.call_deferred(self, again, outside, false)
			# Nur, was wir selbst freigegeben haben. Ist die Frist abgelaufen, kann der Port längst einem anderen Gerät gehören.
			if mapped and not taken and (lease == 0 or Time.get_ticks_msec() - confirmed < lease_msec):
				router.delete_port_mapping(port, PROTOCOL)
		finished.call_deferred(self)

	## Godot nimmt keinen Router, der keine öffentliche Adresse hat oder nicht verbunden ist (IGD_STATUS_DISCONNECTED).
	static func _why_no_gateway(router: Object) -> Problem:
		for i: int in router.get_device_count():
			if router.get_device(i).igd_status == UPNPDevice.IGD_STATUS_DISCONNECTED:
				return Problem.NO_PUBLIC_ADDRESS
		return Problem.NO_ROUTER

	## Der Router muss im Heimnetz stehen; seine Beschreibung könnte auch eine Adresse im Internet nennen.
	static func is_local_url(url: String) -> bool:
		var host := url.get_slice("://", 1).get_slice("/", 0).get_slice(":", 0)
		var ip := host if host.is_valid_ip_address() else IP.resolve_hostname(host, IP.TYPE_IPV4)
		return ip.is_valid_ip_address() and not _is_public(ip)

	static func _problem(code: int) -> Problem:
		match code:
			UPNP.UPNP_RESULT_SUCCESS: return Problem.NONE
			UPNP.UPNP_RESULT_CONFLICT_WITH_OTHER_MAPPING, UPNP.UPNP_RESULT_CONFLICT_WITH_OTHER_MECHANISM: return Problem.TAKEN
		return Problem.REFUSED

	static func _is_public(ip: String) -> bool:
		var parts := ip.split(".")
		if parts.size() != 4:
			return false
		var a := parts[0].to_int()
		var b := parts[1].to_int()
		return not (a in [0, 10, 127] or a >= 224 or (a == 100 and b >= 64 and b < 128) or (a == 169 and b == 254)
				or (a == 172 and b >= 16 and b < 32) or (a == 192 and b == 168) or (a == 192 and b == 0 and parts[2] == "0"))


func start(new_port: int) -> void:
	port = new_port
	address = ""
	permanent = false
	_set_state(State.WORKING, Problem.NONE)
	if _job: # gibt gerade noch die alte Freigabe zurück, danach geht es weiter (_on_finished)
		_next_port = new_port
		_job.stop()
	else:
		_begin(new_port)


func stop() -> void:
	_next_port = 0
	if _job:
		_job.stop()
	_set_state(State.OFF, Problem.NONE)


## Wird gerade noch mit dem Router gesprochen? Der eigene Server wartet damit kurz mit dem Beenden.
func busy() -> bool:
	return _job != null


func _begin(new_port: int) -> void:
	_job = Job.new()
	_job.port = new_port
	_job.renew_msec = renew_msec
	_job.lease_msec = lease_msec
	_job.thread.start(_job.run.bind(make_router.call(), _on_report, _on_finished))


func _on_report(job: Job, new_problem: Problem, new_address: String, is_permanent: bool) -> void:
	if job != _job or state == State.OFF or _next_port != 0:
		return
	address = new_address
	permanent = is_permanent
	_set_state(State.OPEN if new_problem == Problem.NONE else State.FAILED, new_problem)


func _on_finished(job: Job) -> void:
	job.thread.wait_to_finish()
	if job != _job:
		return
	_job = null
	if _next_port != 0:
		var next := _next_port
		_next_port = 0
		_begin(next)


func _set_state(new_state: State, new_problem: Problem) -> void:
	if state != new_state or problem != new_problem:
		state = new_state
		problem = new_problem
		changed.emit()


## Das Spiel geht zu: Freigabe zurückgeben, solange es den Thread noch gibt.
func _exit_tree() -> void:
	if _job:
		_job.stop()
		var until := Time.get_ticks_msec() + exit_msec
		while _job.thread.is_alive():
			if Time.get_ticks_msec() >= until:
				give_up.call()
				return
			OS.delay_msec(10)
		_job.thread.wait_to_finish()
		_job = null


## Was der Betreiber wissen muss, als Servernachricht. Leer = Portfreigabe ist aus.
func message() -> Dictionary:
	match state:
		State.WORKING:
			return Loc.msg("Port %d (UDP) wird im Router freigegeben …", [port])
		State.OPEN:
			if permanent:
				return Loc.msg("Port %d (UDP) ist im Router freigegeben. Dein Router kennt keine Frist: Nach einem Absturz bleibt der Port offen, bis du ihn im Router schließt.", [port])
			return Loc.msg("Port %d (UDP) ist im Router freigegeben.", [port])
		State.FAILED:
			match problem:
				Problem.NO_ROUTER:
					return Loc.msg("Kein Router mit UPnP gefunden. Schalte UPnP im Router ein oder gib Port %d (UDP) dort von Hand frei.", [port])
				Problem.TAKEN:
					return Loc.msg("Port %d ist im Router schon für ein anderes Gerät freigegeben. Nimm einen anderen Port oder lösche dort die alte Freigabe.", [port])
				Problem.NO_PUBLIC_ADDRESS:
					return Loc.msg("Dein Router hat keine eigene öffentliche IPv4-Adresse, eine Portfreigabe reicht deshalb nicht. Frag deinen Internetanbieter danach oder nimm einen gemieteten Server.")
				_:
					return Loc.msg("Der Router hat Port %d nicht freigegeben. Gib ihn (UDP) im Router von Hand frei.", [port])
	return {}


## Ist das eine öffentliche IPv4-Adresse? Private Netze und 100.64.0.0/10 (Anbieter teilt eine Adresse unter vielen Kunden) nicht.
static func is_public(ip: String) -> bool:
	return Job._is_public(ip)
