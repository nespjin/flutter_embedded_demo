& ./build/3.35.1/dart-sdk/bin/dartaotruntime.exe ./build/3.35.1/frontend_server_aot.dart.snapshot --sdk-root build/3.35.1/flutter_patched_sdk/ --target=flutter --output-dill build/3.35.1/kernel_blob.bin lib/main.dart
if($LASTEXITCODE){throw 'Flutter compilation failed'}

