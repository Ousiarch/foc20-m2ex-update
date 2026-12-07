@echo off
cd ..\..
IF EXIST M2EX.exe (
start M2EX.exe @%0\..\Fall_of_Constantinople_2.0.cfg -ai -ignore_win_or_defeat -incremental_autosave:12 -end_of_turn_autosave
) ELSE (
IF EXIST medieval2.exe (
start medieval2.exe @%0\..\Fall_of_Constantinople_2.0.cfg -ai -ignore_win_or_defeat -incremental_autosave:12 -end_of_turn_autosave) ELSE (
    echo ERROR: Cannot find the M2TW executable.
    echo You probably installed the mod into the wrong folder.
    pause
  )
)