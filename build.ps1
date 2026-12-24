param(
    [string]$AndroidSdk = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { "$env:LOCALAPPDATA\Android\Sdk" }),
    [string]$JavaBin = $(if ($env:JAVA_HOME) { "$env:JAVA_HOME\bin" } else { "" }),
    [string]$Keystore = "$PSScriptRoot\module.jks",
    [string]$StorePass = "android",
    [string]$KeyAlias = "module"
)

$ErrorActionPreference = "Stop"
$proj = $PSScriptRoot

# Locate JDK bin (javac + keytool)
if (-not $JavaBin -or -not (Test-Path "$JavaBin\javac.exe")) {
    $javacCmd = Get-Command javac.exe -ErrorAction SilentlyContinue
    if ($javacCmd) {
        $JavaBin = Split-Path $javacCmd.Source -Parent
    } else {
        $found = Get-ChildItem -Path "C:\Program Files" -Filter javac.exe -Recurse -Depth 4 -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $found) { throw "Could not locate javac.exe. Set JAVA_HOME or pass -JavaBin." }
        $JavaBin = Split-Path $found.FullName -Parent
    }
}

# Locate Android SDK build-tools and android.jar
$bt = Get-ChildItem "$AndroidSdk\build-tools" -Directory -ErrorAction Stop | Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
$androidJar = Get-ChildItem "$AndroidSdk\platforms\*\android.jar" -ErrorAction Stop | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName

Write-Host "Using JDK: $JavaBin"
Write-Host "Using Build-Tools: $bt"
Write-Host "Using Platform: $androidJar"

$build = "$proj\build"
if (Test-Path $build) { Remove-Item -Recurse -Force $build }
New-Item -ItemType Directory -Force -Path "$build\stubs-classes", "$build\app-classes", "$build\dex", "$build\res-flat" | Out-Null

# 1. Compile Xposed API stubs (compileOnly - not packaged into classes.dex)
& "$JavaBin\javac.exe" -source 11 -target 11 -d "$build\stubs-classes" `
    "$proj\stubs\de\robv\android\xposed\IXposedHookLoadPackage.java" `
    "$proj\stubs\de\robv\android\xposed\XC_MethodHook.java" `
    "$proj\stubs\de\robv\android\xposed\XposedBridge.java" `
    "$proj\stubs\de\robv\android\xposed\XposedHelpers.java" `
    "$proj\stubs\de\robv\android\xposed\callbacks\XC_LoadPackage.java"
if ($LASTEXITCODE -ne 0) { throw "Stub compilation failed" }

# 2. Compile module sources
& "$JavaBin\javac.exe" -source 11 -target 11 -cp "$androidJar;$build\stubs-classes" -d "$build\app-classes" `
    "$proj\src\com\oneui\statusbaricons\HookEntry.java"
if ($LASTEXITCODE -ne 0) { throw "Module compilation failed" }

# 3. Dex only app classes with d8
$classFiles = Get-ChildItem -Path "$build\app-classes" -Recurse -Filter "*.class" | Select-Object -ExpandProperty FullName
& "$bt\d8.bat" --min-api 34 --lib $androidJar --output "$build\dex" $classFiles
if ($LASTEXITCODE -ne 0) { throw "d8 failed" }

# 4. Compile & link resources with aapt2
& "$bt\aapt2.exe" compile --dir "$proj\res" -o "$build\res-flat\res.zip"
if ($LASTEXITCODE -ne 0) { throw "aapt2 compile failed" }

& "$bt\aapt2.exe" link -o "$build\unsigned.apk" -I $androidJar --manifest "$proj\AndroidManifest.xml" -A "$proj\assets" "$build\res-flat\res.zip" --auto-add-overlay
if ($LASTEXITCODE -ne 0) { throw "aapt2 link failed" }

# 5. Pack classes.dex into APK
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open("$build\unsigned.apk", [System.IO.Compression.ZipArchiveMode]::Update)
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, "$build\dex\classes.dex", "classes.dex", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
$zip.Dispose()

# 6. Zipalign
& "$bt\zipalign.exe" -f -p 4 "$build\unsigned.apk" "$build\aligned.apk"
if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

# 7. Sign APK (generates a local debug keystore if missing)
if (-not (Test-Path $Keystore)) {
    & "$JavaBin\keytool.exe" -genkeypair -keystore $Keystore -storepass $StorePass -keypass $StorePass -alias $KeyAlias -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=OneUIStatusBarIcons, O=Local, C=TR"
    if ($LASTEXITCODE -ne 0) { throw "keytool failed" }
}

$outApk = "$proj\OneUIStatusBarMoreIcons.apk"
& "$bt\apksigner.bat" sign --ks $Keystore --ks-pass "pass:$StorePass" --key-pass "pass:$StorePass" --out $outApk "$build\aligned.apk"
if ($LASTEXITCODE -ne 0) { throw "apksigner failed" }

& "$bt\apksigner.bat" verify --print-certs $outApk
Write-Host "Built APK: $outApk"
