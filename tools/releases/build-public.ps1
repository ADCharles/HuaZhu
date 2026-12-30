[CmdletBinding()]
param(
    [ValidateSet('dev','test','stable','pro')][string]$Edition = 'dev',
    [ValidateSet('android','windows','ios')][string]$Platform = 'android',
    [ValidateRange(1,65535)][int]$TestRevision = 1,
    [switch]$AndroidX64,
    [switch]$Plan,
    [string]$Flutter = 'flutter'
)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'PowerShell 7 is required.' }
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$profile = Get-Content -Raw -LiteralPath (Join-Path $root 'lib/data/client_data.dart')
if ($profile.Trim() -ne 'const bool useLocalCatalog = true;' -or
    !(Select-String -LiteralPath "$root/pubspec.yaml" -Pattern '^name: huazhu$' -Quiet)) {
    throw 'Run this command in the public checkout.'
}
$Edition = $Edition.ToLowerInvariant()
if ($Edition -eq 'pro') { $Edition = 'stable' }
$buildId = if ($Edition -eq 'stable') { 'pro' } else { $Edition }
$Platform = $Platform.ToLowerInvariant()
if ($AndroidX64 -and $Platform -ne 'android') { throw 'AndroidX64 requires Android.' }
$version, $build = & "$PSScriptRoot/resolve-product-version.ps1"
$channel = if ($Edition -eq 'test') { "test.$TestRevision" } else { $Edition }
$architecture = if ($AndroidX64) { 'android-x64' } else { 'android-arm64' }
$arguments = @('build',$Platform,'--release','--target=lib/main.dart',"--build-name=$version","--build-number=$build",
    "--dart-define=ECJTU_EDITION=$buildId","--dart-define=ECJTU_APP_VERSION=$version",
    "--dart-define=ECJTU_BUILD_NUMBER=$build","--dart-define=ECJTU_TEST_REVISION=$TestRevision")
if ($Platform -ne 'windows') { $arguments += '--dart-define=ECJTU_BUNDLE_SOURCE_HAN=false' }
if ($Platform -eq 'android') { $arguments[1] = 'apk'; $arguments += "--target-platform=$architecture" }
if ($Platform -eq 'ios') { $arguments += '--no-codesign' }
$output = "build/public/$version+$build/$channel/$Platform"
if ($AndroidX64) { $output += '-x64' }
if ($Plan) {
    return [pscustomobject]@{ Edition=$Edition; Package="org.huazhu.community.$buildId"; Output=$output; Arguments=$arguments }
}
if ($Platform -eq 'ios' -and !$IsMacOS) { throw 'iOS requires macOS with Xcode.' }
if ($Platform -eq 'windows' -and !$IsWindows) { throw 'The Windows runner requires Windows.' }
Push-Location -LiteralPath $root
$config = "$root/ios/Flutter/PublicChannel.generated.xcconfig"
try {
    if ($Platform -eq 'ios') {
        $display = @{dev='华助·开发版';test='华助·测试版';stable='华助'}[$Edition]
        [IO.File]::WriteAllLines($config, [string[]]@("HUAZHU_CHANNEL=$buildId","HUAZHU_TITLE=$display"))
    }
    & $Flutter @arguments
    if ($LASTEXITCODE) { throw "Build failed ($LASTEXITCODE)." }
    New-Item -ItemType Directory -Path $output -Force | Out-Null
    switch ($Platform) {
        'android' {
            Copy-Item -LiteralPath 'build/app/outputs/flutter-apk/app-release.apk' -Destination "$output/HuaZhu-Community-$channel-$version+$build.apk" -Force
        }
        'windows' {
            $runner = 'build/windows/x64/runner/Release'
            if (!(Test-Path -LiteralPath "$runner/HuaZhu.Community.$buildId.exe")) { throw 'Unexpected Windows runner.' }
            Get-ChildItem -LiteralPath $runner | Where-Object {
                $_.Extension -ne '.exe' -or $_.Name -in @("HuaZhu.Community.$buildId.exe",'assistant_sandbox.exe')
            } | Copy-Item -Destination $output -Recurse -Force
        }
        'ios' {
            & ditto 'build/ios/iphoneos/Runner.app' "$output/Runner.app"
            if ($LASTEXITCODE) { throw 'Failed to stage the app bundle.' }
        }
    }
    Write-Output (Resolve-Path -LiteralPath $output).Path
} finally {
    if ($Platform -eq 'ios' -and (Test-Path -LiteralPath $config)) { Remove-Item -LiteralPath $config }
    Pop-Location
}
