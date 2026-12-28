$ErrorActionPreference='Stop'
New-Item -ItemType Directory -Force build/3.35.1 | Out-Null
$hash='1e9a811bf8e70466596bcf0ea3a8b5adb5f17f7f'
$base="https://storage.googleapis.com/flutter_infra_release/flutter/$hash"
$archives=@{
 '0.zip'="$base/dart-sdk-windows-x64.zip"
 '1.zip'="$base/windows-x64/artifacts.zip"
 '2.zip'="$base/flutter_patched_sdk.zip"
 'zig.zip'='https://ziglang.org/download/0.13.0/zig-windows-x86_64-0.13.0.zip'
 'engine.tar.xz'="https://github.com/ardera/flutter-ci/releases/download/engine%2F$hash/engine-aarch64-generic-debug.tar.xz"
 'embedder.h'="https://raw.githubusercontent.com/flutter/flutter/3.35.1/engine/src/flutter/shell/platform/embedder/embedder.h"
}
foreach ($file in $archives.Keys){
 if (!(Test-Path "build/3.35.1/$file")){
  curl.exe -fLsS --retry 3 --retry-all-errors $archives[$file] -o "build/3.35.1/$file.part"
  if($LASTEXITCODE){throw $file}
  Move-Item "build/3.35.1/$file.part" "build/3.35.1/$file"
 }
 if ($file -ne 'embedder.h'){
  tar -xf "build/3.35.1/$file" -C build/3.35.1
  if($LASTEXITCODE){throw $file}
 }
}

