$ErrorActionPreference='Stop'
$env:ZIG_GLOBAL_CACHE_DIR="$PWD\build\cache"
$env:ZIG_LOCAL_CACHE_DIR="$PWD\build\local"
& .\build\3.35.1\zig-windows-x86_64-0.13.0/zig.exe cc -target aarch64-linux-gnu.2.31 -O2 -rdynamic -I build/3.35.1 runner.c -L build/3.35.1 -lflutter_engine -lc -o build/3.35.1/monitor
if ($LASTEXITCODE) {throw 'native build failed'}
& .\build\3.35.1\zig-windows-x86_64-0.13.0/zig.exe cc -target aarch64-linux-gnu.2.31 -O2 overlay.c -o build/3.35.1/overlay
if($LASTEXITCODE){throw 'overlay build failed'}


