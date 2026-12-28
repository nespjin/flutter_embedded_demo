$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$serial='70cda24084a538fe'
./kernel.ps1
./native.ps1
adb -s $serial shell 'mkdir -p /userdata/flutter-monitor && cd /userdata/flutter-monitor || exit 1; if test -f pid; then p=$(cat pid); if test "$(readlink /proc/$p/exe)" = "$PWD/monitor"; then kill "$p" || exit 1; sleep 1; fi; fi'
if($LASTEXITCODE){throw 'Device unavailable'}
adb -s $serial push build/3.35.1/overlay build/3.35.1/monitor build/3.35.1/kernel_blob.bin build/3.35.1/libflutter_engine.so build/3.35.1/icudtl.dat /userdata/flutter-monitor/
if($LASTEXITCODE){throw 'Upload failed'}
adb -s $serial shell 'cd /userdata/flutter-monitor || exit 1; chmod +x overlay monitor; export LD_LIBRARY_PATH=.; nohup ./monitor >app.log 2>&1 </dev/null & echo $! >pid; sleep 3; cat app.log; kill -0 $(cat pid) && ./overlay'
if($LASTEXITCODE){throw 'Launch failed'}


