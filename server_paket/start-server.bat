@echo off
rem Startet den Mongo-Party-Server. / Starts the Mongo Party server.
rem Beenden: stop-server.bat doppelklicken. / To stop it, double-click stop-server.bat.
chcp 65001 >nul
title Mongo Party Server
cd /d "%~dp0"
if not exist "server-settings.cfg" (
	copy /y "server-settings.template.cfg" "server-settings.cfg" >nul
	echo Einstellungsdatei angelegt / settings file created: server-settings.cfg
)
if not exist "MongoParty-Server.console.exe" (
	echo FEHLER / ERROR: MongoParty-Server.console.exe fehlt / is missing.
	pause
	exit /b 1
)
if exist ".stop-server" del ".stop-server"
echo Beenden / stop: stop-server.bat
"MongoParty-Server.console.exe" --headless -- --server --server-config "%~dp0server-settings.cfg" --stop-file "%~dp0.stop-server" %*
echo.
echo Der Server ist beendet. / The server has stopped.
pause
