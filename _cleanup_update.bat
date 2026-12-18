@echo off
echo Fall of Constantinople 2.0 update - cleanup
echo Deleting 25 obsolete files and 1 renamed script module...
echo.
if exist "%~dp0data\animations\engine\siege_mortar_commence.cas" del /f /q "%~dp0data\animations\engine\siege_mortar_commence.cas"
if exist "%~dp0data\animations\engine\siege_mortar_default.cas" del /f /q "%~dp0data\animations\engine\siege_mortar_default.cas"
if exist "%~dp0data\animations\engine\siege_mortar_idle.cas" del /f /q "%~dp0data\animations\engine\siege_mortar_idle.cas"
if exist "%~dp0data\animations\engine\siege_mortar_moving.cas" del /f /q "%~dp0data\animations\engine\siege_mortar_moving.cas"
if exist "%~dp0data\animations\engine\siege_mortar_recover.cas" del /f /q "%~dp0data\animations\engine\siege_mortar_recover.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_attack_commence.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_attack_commence.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_attack_idle.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_attack_idle.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_attack_recover.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_attack_recover.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_crank1.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_crank1.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_crank2.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_crank2.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_crank3.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_crank3.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_default.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_default.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_idle.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_idle.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_idle2moving.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_idle2moving.cas"
if exist "%~dp0data\animations\engine\siege_serpentine_moving2idle.cas" del /f /q "%~dp0data\animations\engine\siege_serpentine_moving2idle.cas"
if exist "%~dp0data\animations\engine\sml_ribault_commence.cas" del /f /q "%~dp0data\animations\engine\sml_ribault_commence.cas"
if exist "%~dp0data\animations\engine\sml_ribault_idle_to_moving.cas" del /f /q "%~dp0data\animations\engine\sml_ribault_idle_to_moving.cas"
if exist "%~dp0data\animations\engine\sml_ribault_idle.cas" del /f /q "%~dp0data\animations\engine\sml_ribault_idle.cas"
if exist "%~dp0data\animations\engine\sml_ribault_moving_to_idle.cas" del /f /q "%~dp0data\animations\engine\sml_ribault_moving_to_idle.cas"
if exist "%~dp0data\animations\engine\sml_ribault_recover.cas" del /f /q "%~dp0data\animations\engine\sml_ribault_recover.cas"
if exist "%~dp0data\siege_engines\bonemaps\mortar.xml" del /f /q "%~dp0data\siege_engines\bonemaps\mortar.xml"
if exist "%~dp0data\siege_engines\siege_mortar.mesh" del /f /q "%~dp0data\siege_engines\siege_mortar.mesh"
if exist "%~dp0data\siege_engines\siege_serpentine.mesh" del /f /q "%~dp0data\siege_engines\siege_serpentine.mesh"
if exist "%~dp0data\siege_engines\small_ribault.mesh" del /f /q "%~dp0data\siege_engines\small_ribault.mesh"
if exist "%~dp0script\modules\ottoman_campaigns.nut" del /f /q "%~dp0script\modules\ottoman_campaigns.nut"
if exist "%~dp0data\world\maps\base\desert_regions.tga" del /f /q "%~dp0data\world\maps\base\desert_regions.tga"
echo.
echo Cleanup complete. You can delete this script,
echo DELETE_THESE.txt and README_UPDATE.txt now.
pause
del "%~f0"
