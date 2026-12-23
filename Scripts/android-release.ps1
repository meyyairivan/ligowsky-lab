<#
.SYNOPSIS
  LIGOWSKY for Android: one command from a clean checkout to a signed release APK and AAB (phase A8, gate row 4).

.DESCRIPTION
  Needs:
    * PowerShell 7 (pwsh) on Windows, macOS or Linux.
    * Git Bash (or any bash) for ligowsky_flutter/tool/ci.sh: found from git (Git for Windows' bin\bash.exe), or set
      LIGOWSKY_BASH to its path. On Windows the bare "bash" can be WSL's, which has no Flutter, so it is not used.
    * Flutter 3.50.0 on the PATH (pubspec.yaml refuses any other version), the Android SDK (ANDROID_HOME, else
      %LOCALAPPDATA%\Android\Sdk) with build-tools (aapt2, apksigner), and a JDK's keytool (Android Studio's jbr,
      or JAVA_HOME).
    * LIGOWSKY_KEY_PROPERTIES: the path of your key.properties, OUTSIDE the repository (docs/android/release.md).

  Steps, each stops the script on failure:
    1. the key file is set, exists and is outside the repository (the Gradle build checks it again);
    2. no keystore, key.properties, private key or password-like line in the repository (own grep + check_secrets);
    3. bash tool/ci.sh --no-apk: pub get with the lock file, format, analyze, hard-coded values, interfaces,
       secrets, versions, every package's tests;
    4. the build number in app/pubspec.yaml (the one place) is raised by one, AppInfo with it (-NoBump: kept);
    5. flutter build apk --release and flutter build appbundle --release, Dart symbols split out (kept beside the
       outputs, needed to read a crash);
    6. checks of the outputs: version name and code, signed with the release key (not the debug key), permissions
       exactly the agreed list, no service at all; SHA-256 of each file.
  The outputs land in ligowsky_flutter/build/release/<name>+<build>/ with SHA256SUMS.txt.

.EXAMPLE
  $env:LIGOWSKY_KEY_PROPERTIES = 'D:\keys\ligowsky\key.properties'
  pwsh Scripts/android-release.ps1
#>
[CmdletBinding()]
param(
  # Build the current build number again instead of raising it.
  [switch] $NoBump,
  # Only step 6: check an existing release folder (ligowsky_flutter/build/release/<name>+<build>); builds nothing.
  [string] $Check
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$flutterDir = Join-Path $repo 'ligowsky_flutter'
$appDir = Join-Path $flutterDir 'app'

# The agreed permissions of the release (owner's decisions of A4 and A7), the one Android adds for every app
# that registers a receiver on API 33+ (A7 gate row 10). No billing permission: the app is free (ADR-024).
$agreedPermissions = @(
  'android.permission.INTERNET',
  'android.permission.RECORD_AUDIO',
  'android.permission.ACCESS_NETWORK_STATE',
  'android.permission.ACCESS_COARSE_LOCATION',
  'android.permission.POST_NOTIFICATIONS',
  'com.arthagnanam.ligowsky.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
) | Sort-Object

# The services the release may declare: none. The Play Billing Library's two (ADR-023) left with it (ADR-024).
$agreedServices = @()

function Step([string] $text) { Write-Host "`n==== $text" -ForegroundColor Cyan }
function Fail([string] $text) { Write-Host "FAILED: $text" -ForegroundColor Red; exit 1 }

function Invoke-In([string] $dir, [scriptblock] $block) {
  Push-Location $dir
  try { & $block } finally { Pop-Location }
}

function Find-Bash {
  if ($env:LIGOWSKY_BASH) { return $env:LIGOWSKY_BASH }
  if (-not $IsWindows) { return (Get-Command bash).Source }
  $git = Get-Command git -ErrorAction SilentlyContinue
  if ($git) {
    $candidate = Join-Path (Split-Path (Split-Path $git.Source)) 'bin\bash.exe'
    if (Test-Path $candidate) { return $candidate }
  }
  $default = 'C:\Program Files\Git\bin\bash.exe'
  if (Test-Path $default) { return $default }
  Fail 'Git Bash not found. Install Git for Windows or set LIGOWSKY_BASH to bash.exe.'
}

function Find-BuildTool([string] $name) {
  $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } `
    elseif ($IsWindows) { Join-Path $env:LOCALAPPDATA 'Android\Sdk' } else { Join-Path $HOME 'Android/Sdk' }
  $ext = if ($IsWindows) { @('.exe', '.bat') } else { @('') }
  $tools = Get-ChildItem (Join-Path $sdk 'build-tools') -Directory -ErrorAction SilentlyContinue |
    Sort-Object { [version]($_.Name -replace '[^\d.].*$', '') } -Descending
  foreach ($dir in $tools) {
    foreach ($e in $ext) {
      $p = Join-Path $dir.FullName "$name$e"
      if (Test-Path $p) { return $p }
    }
  }
  Fail "$name not found under $sdk\build-tools. Install the Android SDK build-tools."
}

function Find-Keytool {
  $candidates = @()
  if ($env:JAVA_HOME) { $candidates += Join-Path $env:JAVA_HOME 'bin/keytool' }
  if ($IsWindows) { $candidates += 'C:\Program Files\Android\Android Studio\jbr\bin\keytool' }
  else { $candidates += '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool' }
  foreach ($c in $candidates) {
    foreach ($p in @($c, "$c.exe")) { if (Test-Path $p) { return $p } }
  }
  $k = Get-Command keytool -ErrorAction SilentlyContinue
  if ($k) { return $k.Source }
  Fail 'keytool not found. Set JAVA_HOME to a JDK (Android Studio: <install>\jbr).'
}

function Test-Inside([string] $path, [string] $root) {
  $full = [IO.Path]::GetFullPath($path)
  $rootFull = [IO.Path]::GetFullPath($root).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
  return $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)
}

$started = Get-Date
Write-Host "LIGOWSKY Android release  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  repository $repo"
Write-Host "PowerShell $($PSVersionTable.PSVersion)"

# ---- 1. the key ------------------------------------------------------------------------------------------------
if (-not $Check) {
Step '1. release key (LIGOWSKY_KEY_PROPERTIES, outside the repository)'
$keyProperties = $env:LIGOWSKY_KEY_PROPERTIES
if (-not $keyProperties) { Fail 'LIGOWSKY_KEY_PROPERTIES is not set. See docs/android/release.md.' }
if (-not (Test-Path $keyProperties -PathType Leaf)) { Fail "LIGOWSKY_KEY_PROPERTIES names $keyProperties, which is not a file." }
if (Test-Inside $keyProperties $repo) { Fail "key.properties ($keyProperties) is inside the repository. Move it outside." }
$storeLine = (Get-Content $keyProperties | Where-Object { $_ -match '^\s*storeFile\s*=' } | Select-Object -First 1)
if (-not $storeLine) { Fail "key.properties ($keyProperties) has no storeFile." }
$store = ($storeLine -replace '^\s*storeFile\s*=\s*', '').Trim()
if (-not [IO.Path]::IsPathRooted($store)) { $store = Join-Path (Split-Path $keyProperties) $store }
if (-not (Test-Path $store -PathType Leaf)) { Fail "the keystore named in key.properties ($store) is not a file." }
if (Test-Inside $store $repo) { Fail "the keystore ($store) is inside the repository. Move it outside." }
Write-Host "key.properties: $keyProperties (outside the repository; values not read here)"
Write-Host "keystore:       $store (outside the repository)"
}

$bash = Find-Bash
$aapt2 = Find-BuildTool 'aapt2'
$apksigner = Find-BuildTool 'apksigner'
$keytool = Find-Keytool
# apksigner is a Java program: without JAVA_HOME or java on the PATH it stops ("JAVA_HOME is not set"). The JDK
# that holds keytool is used.
if (-not $env:JAVA_HOME -and -not (Get-Command java -ErrorAction SilentlyContinue)) {
  $env:JAVA_HOME = Split-Path (Split-Path $keytool)
}
Write-Host "JAVA_HOME: $env:JAVA_HOME"
Write-Host "bash:      $bash"
Write-Host "aapt2:     $aapt2"
Write-Host "apksigner: $apksigner"
Write-Host "keytool:   $keytool"

if ($Check) {
  # -Check: the outputs of an earlier run, steps 2 to 5 left out.
  $out = (Resolve-Path $Check).Path
  $label = Split-Path $out -Leaf
  if ($label -notmatch '^(\d+\.\d+\.\d+)\+(\d+)$') { Fail "-Check wants a release folder named <name>+<build>, not $label" }
  $versionName = $Matches[1]
  $versionCode = $Matches[2]
  $apk = Join-Path $out "ligowsky-$label.apk"
  $aab = Join-Path $out "ligowsky-$label.aab"
  Write-Host "checking $out (nothing is built)"
} else {
# ---- 2. no secret in the repository (gate A8 row 8) ------------------------------------------------------------
Step '2. no keystore, key.properties, private key or password-like line in the repository (gate A8 row 8)'
$skip = '[\\/](build|\.dart_tool|\.gradle|\.cxx|\.idea|node_modules|Pods|DerivedData|\.git|\.kotlin)([\\/]|$)'
$files = Get-ChildItem $repo -Recurse -File -Force -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName.Substring($repo.Length) -notmatch $skip }
$keyFiles = $files | Where-Object {
  $_.Name -match '(^key\.properties$|^keystore\.properties$|\.jks$|\.keystore$|\.p12$|\.pfx$|\.pem$|\.p8$|^upload-keystore)'
}
$pattern = '((store_?password|key_?password|keystore_?password|signing_?password|storepass|keypass)["'']?\s*[=:]\s*|' +
  '-(storepass|keypass)\s+)["'']?[^\s"''$<>{}()\[\]]{6,}|-----BEGIN [A-Z ]*PRIVATE KEY-----'
$textFiles = $files | Where-Object { $_.Extension -match '^\.(dart|kt|kts|gradle|properties|java|swift|yaml|yml|json|xml|plist|md|txt|sh|ps1|py|pro|toml|env)$' -and $_.Length -lt 4MB }
$lines = $textFiles | Select-String -Pattern $pattern -CaseSensitive:$false |
  Where-Object { $_.Line -notmatch 'getProperty\(|getenv|\$env:|:env\b|<[^>]+>' }
$grepFindings = @($keyFiles | ForEach-Object { "$($_.FullName.Substring($repo.Length + 1)): key file" }) +
  @($lines | ForEach-Object { "$($_.Path.Substring($repo.Length + 1)):$($_.LineNumber): password-like line (value not shown)" })
Write-Host "grep: $($files.Count) files looked at, $($textFiles.Count) read, $($grepFindings.Count) finding(s)"
if ($grepFindings.Count -gt 0) { $grepFindings | ForEach-Object { Write-Host "  $_" }; Fail 'secrets in the repository' }
Invoke-In $flutterDir { dart run tool/check_secrets.dart }

# ---- 3. the whole check: format, analyze, checks, all tests ----------------------------------------------------
Step '3. bash tool/ci.sh --no-apk (format, analyze, checks, every test)'
Invoke-In $flutterDir { & $bash tool/ci.sh --no-apk }

# ---- 4. version ------------------------------------------------------------------------------------------------
Step '4. version (one place: app/pubspec.yaml)'
$before = Invoke-In $flutterDir { dart run tool/version.dart }
Write-Host "before: $before"
if ($NoBump) {
  $after = $before
  Write-Host 'build number kept (-NoBump)'
} else {
  $after = Invoke-In $flutterDir { dart run tool/version.dart bump }
  Write-Host "after:  $after   (app/pubspec.yaml and AppInfo in app/lib/app_settings.dart)"
}
if ("$after" -notmatch '^name=(\S+) build=(\d+)$') { Fail "unexpected version line: $after" }
$versionName = $Matches[1]
$versionCode = $Matches[2]
$label = "$versionName+$versionCode"

# ---- 5. build --------------------------------------------------------------------------------------------------
$out = Join-Path $flutterDir "build/release/$label"
$symbols = Join-Path $out 'debug-symbols'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $symbols | Out-Null

Step "5a. flutter build apk --release ($label)"
Invoke-In $appDir { flutter build apk --release --split-debug-info="$symbols" }
Step "5b. flutter build appbundle --release ($label)"
Invoke-In $appDir { flutter build appbundle --release --split-debug-info="$symbols" }

$apk = Join-Path $out "ligowsky-$label.apk"
$aab = Join-Path $out "ligowsky-$label.aab"
Copy-Item (Join-Path $appDir 'build/app/outputs/flutter-apk/app-release.apk') $apk
Copy-Item (Join-Path $appDir 'build/app/outputs/bundle/release/app-release.aab') $aab
$mapping = Join-Path $appDir 'build/app/outputs/mapping/release/mapping.txt'
if (Test-Path $mapping) { Copy-Item $mapping (Join-Path $out 'r8-mapping.txt') }
}

# ---- 6. checks of the outputs ----------------------------------------------------------------------------------
Step '6a. version in the APK'
$badging = & $aapt2 dump badging $apk
$package = $badging | Where-Object { $_ -like 'package:*' } | Select-Object -First 1
Write-Host $package
if ($package -notmatch "versionCode='$versionCode'" -or $package -notmatch "versionName='$([regex]::Escape($versionName))'") {
  Fail "the APK's version is not $label"
}

Step '6b. signature: the release key, not the debug key'
$apkCert = & $apksigner verify --verbose --print-certs $apk 2>$null # stderr: the JDK's native-access warnings
$apkCert | Where-Object { $_ -match 'Verified using .*: true|Signer.* certificate (DN|SHA-256 digest):|Number of signers' } | ForEach-Object { Write-Host $_ }
if (-not ($apkCert -match '^Verifies$')) { Fail 'apksigner does not verify the APK' }
if ($apkCert -match 'CN=Android Debug') { Fail 'the APK is signed with the debug key' }
$aabCert = & $keytool -printcert -jarfile $aab 2>$null
$aabCert | Where-Object { $_ -match '^\s*(Owner|SHA256):' } | ForEach-Object { Write-Host "AAB $($_.Trim())" }
if (-not ($aabCert -match '^Owner:')) { Fail 'the AAB is not signed' }
if ($aabCert -match 'CN=Android Debug') { Fail 'the AAB is signed with the debug key' }
# apksigner names the line after the scheme it verified ("V2 Signer: certificate SHA-256 digest: …"); one signer.
$apkSha = "$(@($apkCert | Where-Object { $_ -match 'Signer.* certificate SHA-256 digest:' })[0])" -replace '.*digest:\s*', ''
$aabSha = ("$(@($aabCert | Where-Object { $_ -match '^\s*SHA256:' })[0])" -replace '.*SHA256:\s*', '' -replace ':', '').ToLower()
if ($apkSha -notmatch '^[0-9a-f]{64}$') { Fail "no certificate SHA-256 read from apksigner ('$apkSha')" }
if ($aabSha -notmatch '^[0-9a-f]{64}$') { Fail "no certificate SHA-256 read from keytool ('$aabSha')" }
if ($apkSha -ne $aabSha) { Fail "APK and AAB are signed with different certificates ($apkSha / $aabSha)" }
Write-Host "APK and AAB: the same certificate"

Step '6c. permissions and services (aapt2 dump permissions, dump xmltree)'
$dumped = & $aapt2 dump permissions $apk
$dumped | ForEach-Object { Write-Host $_ }
$permissions = @($dumped | Where-Object { $_ -match "^uses-permission: name='([^']+)'" } | ForEach-Object {
    ([regex]::Match($_, "name='([^']+)'")).Groups[1].Value }) | Sort-Object -Unique
$extra = @($permissions | Where-Object { $_ -notin $agreedPermissions })
$missing = @($agreedPermissions | Where-Object { $_ -notin $permissions })
if ($extra.Count -gt 0) { Fail "permissions not agreed: $($extra -join ', ')" }
if ($missing.Count -gt 0) { Fail "agreed permissions missing from the APK: $($missing -join ', ')" }
$tree = & $aapt2 dump xmltree --file AndroidManifest.xml $apk
# every <service> by its name: the first android:name after the element's line
$services = @()
for ($i = 0; $i -lt $tree.Count; $i++) {
  if ($tree[$i] -notmatch '^\s*E: service\b') { continue }
  $name = '(no name)'
  for ($j = $i + 1; $j -lt $tree.Count -and $tree[$j] -notmatch '^\s*E: '; $j++) {
    if ($tree[$j] -match ':name\(0x[0-9a-f]+\)="([^"]+)"') { $name = $Matches[1]; break }
  }
  $services += $name
}
$services = @($services | Sort-Object -Unique)
$extraServices = @($services | Where-Object { $_ -notin $agreedServices })
if ($extraServices.Count -gt 0) { Fail "the manifest declares a service that is not agreed: $($extraServices -join ', ')" }
if (@($tree | Where-Object { $_ -match 'foregroundServiceType' }).Count -gt 0) { Fail 'the manifest declares a foreground service' }
Write-Host "APK: $($permissions.Count) permissions, exactly the agreed list; services: $($services.Count) ($($services -join ', ')), none agreed, none in the foreground"

# The AAB's manifest is a protocol buffer; its strings are plain UTF-8, so the permission names are read from it.
# A name there is not always a uses-permission: android.permission.DUMP is the guard on androidx's
# ProfileInstallReceiver (android:permission, only the shell may call it). So the rule for the AAB is: it requests
# every agreed permission and names no permission that the checked APK manifest does not name.
$apkNames = @([regex]::Matches(($tree -join "`n"), '(android\.permission\.[A-Z_]+|com\.android\.vending\.BILLING|com\.arthagnanam\.ligowsky\.[A-Z_]+_PERMISSION)') |
  ForEach-Object { $_.Value }) | Sort-Object -Unique
Write-Host "APK manifest names (uses-permission and component guards): $($apkNames -join ', ')"
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($aab)
try {
  $entry = $zip.GetEntry('base/manifest/AndroidManifest.xml')
  $ms = New-Object IO.MemoryStream
  $s = $entry.Open(); $s.CopyTo($ms); $s.Dispose()
  $text = [Text.Encoding]::UTF8.GetString($ms.ToArray())
} finally { $zip.Dispose() }
$aabPermissions = @([regex]::Matches($text, '(android\.permission\.[A-Z_]+|com\.android\.vending\.BILLING|com\.arthagnanam\.ligowsky\.[A-Z_]+_PERMISSION)') |
  ForEach-Object { $_.Value }) | Sort-Object -Unique
$aabExtra = @($aabPermissions | Where-Object { $_ -notin $apkNames })
$aabMissing = @($agreedPermissions | Where-Object { $_ -notin $aabPermissions })
if ($aabExtra.Count -gt 0) { Fail "the AAB names permissions the APK does not: $($aabExtra -join ', ')" }
if ($aabMissing.Count -gt 0) { Fail "agreed permissions missing from the AAB: $($aabMissing -join ', ')" }
if ($text -match 'foregroundServiceType|android\.app\.Service\b') { Fail 'the AAB declares a foreground service or a service of its own' }
Write-Host "AAB: $($aabPermissions.Count) permission names in its manifest ($($aabPermissions -join ', ')): the agreed list, plus only guards the APK names"

Step '6d. SHA-256'
$sums = foreach ($f in @($apk, $aab)) {
  $h = (Get-FileHash $f -Algorithm SHA256).Hash.ToLower()
  $size = (Get-Item $f).Length
  Write-Host ("{0}  {1}  ({2:N1} MB, {3:N0} bytes)" -f $h, (Split-Path $f -Leaf), ($size / 1MB), $size)
  "$h  $(Split-Path $f -Leaf)"
}
$sums | Set-Content -Encoding utf8 (Join-Path $out 'SHA256SUMS.txt')

Step "release $label built and checked in $([int]((Get-Date) - $started).TotalMinutes) min"
Write-Host "folder:  $out"
Write-Host "APK:     $(Split-Path $apk -Leaf)   (install: adb install -r <file>)"
Write-Host "AAB:     $(Split-Path $aab -Leaf)   (Google Play, phase A9)"
Write-Host "symbols: debug-symbols\ (keep with this release: flutter symbolize needs them to read a crash)"
Write-Host "version: $label   certificate SHA-256: $apkSha"
