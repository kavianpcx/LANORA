param([Parameter(Mandatory=$true)][string]$Installer)
$ErrorActionPreference='Stop'
$root=Join-Path $env:RUNNER_TEMP 'LANORA-Room-Modes-QA'
New-Item $root -ItemType Directory -Force | Out-Null
$dest=Join-Path $root 'Installed'
$exe=(Resolve-Path $Installer).Path
$s=Start-Process $exe -ArgumentList '/S', "/D=$dest" -Wait -PassThru
if($s.ExitCode -ne 0){throw 'Preview installer failed'}
$app=Get-ChildItem $dest -Recurse -Filter 'lanora-desktop.exe' -File | Select-Object -First 1
$core=Get-ChildItem $dest -Recurse -Filter 'easytier-core.exe' -File | Select-Object -First 1
if(!$app -or !$core){throw 'Installed application or shipped engine is missing'}
& $core.FullName --version
if($LASTEXITCODE -ne 0){throw 'Installed EasyTier cannot execute'}

$env:CGO_ENABLED='0'
$server=Join-Path $root 'lanora-api.exe'
Push-Location services/api
try {
  & go build -mod=readonly -trimpath -o "$server" ./cmd/lanora-api
  if($LASTEXITCODE -ne 0){throw 'Exact source fixture API did not build'}
} finally {Pop-Location}
Copy-Item tests/native-room-modes.cjs "$root/native-room-modes.cjs"
Push-Location $root
try {
  npm install --ignore-scripts --no-audit --no-fund --save-exact playwright@1.58.2
  if($LASTEXITCODE -ne 0){throw 'Native test harness dependency unavailable'}
} finally {Pop-Location}

$relayAddress=(Get-NetIPConfiguration|Where-Object {$_.IPv4DefaultGateway -and $_.IPv4Address}|Select-Object -First 1).IPv4Address.IPAddress|Select-Object -First 1
if(!$relayAddress -or $relayAddress -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)'){throw 'Private Windows fixture adapter unavailable'}
$env:LANORA_RELAY_PEER_URL="tcp://${relayAddress}:18469"
$env:LANORA_ALLOWED_ORIGINS='tauri://localhost,http://tauri.localhost,https://tauri.localhost'
$env:LANORA_ADMIN_TOKEN=[Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
$relaySecret=[Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
$relayArgs=@('--no-tun','--network-name','lanora-room-modes-test-relay','--network-secret',$relaySecret,
  '--listeners',$env:LANORA_RELAY_PEER_URL,'--relay-network-whitelist','lanora-*','--rpc-portal','127.0.0.1:18470')
$relay=$null
function Stop-FixtureProcess($process) {
  if($process -and !$process.HasExited){
    Stop-Process -Id $process.Id -ErrorAction SilentlyContinue
    $null=$process.WaitForExit(5000)
  }
}
try {
  $relay=Start-Process $core.FullName -ArgumentList $relayArgs -PassThru -WindowStyle Hidden -RedirectStandardOutput "$root/relay.stdout" -RedirectStandardError "$root/relay.stderr"
  $relayUp=$false
  for($n=0;$n -lt 25;$n++){
    $tcp=[System.Net.Sockets.TcpClient]::new()
    try{$tcp.Connect($relayAddress,18469);$relayUp=$true;break} catch{} finally{$tcp.Dispose()}
    if($relay.HasExited){throw 'Disposable relay exited'}
    Start-Sleep -Milliseconds 400
  }
  if(!$relayUp){throw 'Disposable relay never started on the private adapter'}
  $i=0
  foreach($scenario in @('direct','shared-host','shared-guest')){
    $i++
    $apiPort=18480+$i
    $cdpPort=18490+$i
    $env:LANORA_ROOM_MODE=if($scenario -eq 'direct'){'direct'}else{'shared'}
    $env:LANORA_LISTEN_ADDR="127.0.0.1:$apiPort"
    $env:LANORA_DB_PATH=Join-Path $root "$scenario.sqlite"
    $env:LANORA_QA_API="http://127.0.0.1:$apiPort"
    $env:LANORA_QA_CDP="http://127.0.0.1:$cdpPort"
    $env:LANORA_QA_SCENARIO=$scenario
    $env:LANORA_QA_NATIVE_RESULT=Join-Path $root "$scenario-result.json"
    $env:WEBVIEW2_USER_DATA_FOLDER=Join-Path $root "webview-$scenario"
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS="--remote-debugging-address=127.0.0.1 --remote-debugging-port=$cdpPort --no-proxy-server"
    $api=$null; $desktop=$null
    try {
      $api=Start-Process $server -PassThru -WindowStyle Hidden -RedirectStandardOutput "$root/$scenario-api.stdout" -RedirectStandardError "$root/$scenario-api.stderr"
      $ok=$false
      for($n=0;$n -lt 30;$n++){
        try {
          $cfg=Invoke-RestMethod "$env:LANORA_QA_API/api/v1/connection-info" -TimeoutSec 2
          if($cfg.roomMode -eq $env:LANORA_ROOM_MODE){$ok=$true;break}
        } catch{}
        if($api.HasExited){throw 'Disposable preview API exited'}
        Start-Sleep -Milliseconds 350
      }
      if(!$ok){throw 'Preview API did not advertise its intended room mode'}
      $desktop=Start-Process $app.FullName -PassThru
      node "$root/native-room-modes.cjs"
      if($LASTEXITCODE -ne 0){throw "$scenario did not pass the installed-client flow"}
      $data=Get-Content $env:LANORA_QA_NATIVE_RESULT -Raw | ConvertFrom-Json
      $match=Get-NetIPAddress -IPAddress $data.ip -AddressFamily IPv4 -ErrorAction SilentlyContinue
      if(!$match){throw "$scenario IP was not present on the real Windows adapter"}
      Write-Host "$scenario confirmed the app's virtual IPv4 on the Windows network adapter."
    } finally {
      if($desktop -and !$desktop.HasExited){
        if(!$desktop.CloseMainWindow() -or !$desktop.WaitForExit(10000)){
          Get-CimInstance Win32_Process -Filter "ParentProcessId=$($desktop.Id) AND Name='easytier-core.exe'" | ForEach-Object {Stop-Process -Id $_.ProcessId -ErrorAction SilentlyContinue}
          Stop-FixtureProcess $desktop
        }
      }
      Stop-FixtureProcess $api
    }
  }
} finally {
  Stop-FixtureProcess $relay
}
