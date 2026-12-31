@echo off
setlocal
cd /d "%~dp0Astro\Binaries\Win64"
set SteamAppId=361420
start "" "Astro-Win64-Shipping.exe" "-UserDir=%~dp0FrontierProfile" -NoSplash
