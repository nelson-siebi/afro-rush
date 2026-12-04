@echo off
title LUZOR — Test LAN 2 PC en local
set "GODOT=E:\Godot_v4.6.1-stable_win64.exe\Godot_v4.6.1-stable_win64.exe"
set "PROJ=%~dp0"

echo ========================================================
echo   LUZOR (Nelsius Studio) — Test Multijoueur LAN Local
echo ========================================================
echo.
echo [1/2] Lancement Fenetre 1 (PC Hote - Gauche)...
start "LUZOR PC 1 (Hote)" "%GODOT%" --path "%PROJ%" --resolution 660x540 --position 16,80 -- --open-page lan

timeout /t 2 /nobreak >nul

echo [2/2] Lancement Fenetre 2 (PC Client - Droite)...
start "LUZOR PC 2 (Client)" "%GODOT%" --path "%PROJ%" --resolution 660x540 --position 690,80 -- --open-page lan

echo.
echo Pret ! Dans la Fenetre 1 clique "HEBERGER UNE PARTIE LAN",
echo puis dans la Fenetre 2 clique "REJOINDRE" des qu'elle apparait.
timeout /t 4 >nul
