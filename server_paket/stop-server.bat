@echo off
rem Beendet den laufenden Server sauber: Spieler verabschieden, Port im Router schliessen.
rem Stops the running server cleanly: say goodbye to players, close the port on the router.
type nul > "%~dp0.stop-server"
echo Der Server wird beendet, das dauert ein paar Sekunden. / Stopping the server, this takes a few seconds.
ping -n 6 127.0.0.1 >nul
