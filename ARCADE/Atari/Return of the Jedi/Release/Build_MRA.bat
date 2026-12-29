@echo off
for %%f in (*.mra) do (
    echo Verarbeite "%%f"...
    mra -A "%%f"
)
echo Fertig!
pause
