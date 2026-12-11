@echo off
cd ..\..\
IF EXIST M2EX.exe (start M2EX.exe @%0\..\Fall_of_Constantinople_2.0.cfg --editor.campaign=imperial_campaign) ELSE (
echo ERROR: Cannot find the M2TW executable.
pause
)
