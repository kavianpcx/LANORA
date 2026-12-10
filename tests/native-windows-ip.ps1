$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
$elevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Host "Runner token privileges: Administrator=$elevated. Test starts the installed app with this same process token, without RunAs."

$root = Join-Path $env:RUNNER_TEMP 'LANORA-Native-QA'
New-Item $root -ItemType Directory -Force | Out-Null
$setup = Join-Path $root 'LANORA-Setup.exe'
$expected = '8f21ece56d7ceb219b7a5157554b217261daf9e66dde902efe57fb103428cf98'
$installerUrl = 'https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe'
& curl.exe --fail --location --retry 3 "$installerUrl" -o "$setup"
if ($LASTEXITCODE -ne 0 -or (Get-FileHash $setup -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
  throw 'Published installer SHA-256 mismatch or download failed'
}
Write-Host "Exact published installer SHA-256: $expected"
$destination = Join-Path $root 'Installed'
$install = Start-Process $setup -ArgumentList '/S', "/D=$destination" -Wait -PassThru
if ($install.ExitCode -ne 0) { throw 'Windows installer returned failure' }
$appPath = Get-ChildItem $destination -Filter 'lanora-desktop.exe' -Recurse -File | Select-Object -First 1
$core = Get-ChildItem $destination -Filter 'easytier-core.exe' -Recurse -File | Select-Object -First 1
$cli = Get-ChildItem $destination -Filter 'easytier-cli.exe' -Recurse -File | Select-Object -First 1
if (!$appPath -or !$core -or !$cli) { throw 'Installed LANORA or bundled EasyTier program missing' }
$wintunPackaged = [bool](Get-ChildItem $destination -Filter 'wintun*.dll' -Recurse -File | Select-Object -First 1)
Write-Host "Standalone Wintun DLL present in installed package: $wintunPackaged (binary may bundle its own)."

& $core.FullName --version
if ($LASTEXITCODE -ne 0) { throw 'Installed EasyTier cannot execute' }

$env:CGO_ENABLED = '0'
$serverExe = Join-Path $root 'lanora-api.exe'
Push-Location qa-server/services/api
try {
  & go build -trimpath -o "$serverExe" ./cmd/lanora-api
  if ($LASTEXITCODE -ne 0) { throw 'Go fixture server build failed' }
} finally { Pop-Location }

Copy-Item ./tests/native-windows-ip.cjs $root
Push-Location $root
try {
  npm install --ignore-scripts --no-audit --no-fund --save-exact playwright@1.58.2
  if ($LASTEXITCODE -ne 0) { throw 'Playwright test harness install failed' }
} finally { Pop-Location }

$env:LANORA_LISTEN_ADDR = '127.0.0.1:18468'
$env:LANORA_DB_PATH = Join-Path $root 'qa.sqlite'
# The tagged source implements the original alpha.3 passwordless API. Only
# this fresh local fixture is changed, using a random single-run admin token.
$env:LANORA_ADMIN_TOKEN = [Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
$env:LANORA_SHARED_NETWORK_CODE = [Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(16)).ToLowerInvariant()
$env:LANORA_RELAY_PEER_URL = 'tcp://127.0.0.1:18469'
$env:LANORA_ALLOWED_ORIGINS = 'tauri://localhost,http://tauri.localhost,https://tauri.localhost'
$env:LANORA_QA_CDP = 'http://127.0.0.1:18467'
$env:LANORA_QA_API = 'http://127.0.0.1:18468'
$env:LANORA_QA_NATIVE_RESULT = Join-Path $root 'native-result.json'
$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = '--remote-debugging-address=127.0.0.1 --remote-debugging-port=18467 --no-proxy-server'
$env:WEBVIEW2_USER_DATA_FOLDER = Join-Path $root 'WebView'
$relaySecret = [Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
$relayArgs = @('--no-tun', '--network-name', 'lanora-qa-relay-control', '--network-secret', $relaySecret,
  '--listeners', 'tcp://127.0.0.1:18469', '--relay-network-whitelist', 'lanora-*')
$relay = $null
$api = $null
$desktop = $null
$observation = $null
try {
  $relay = Start-Process $core.FullName -ArgumentList $relayArgs -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $root 'relay.stdout') -RedirectStandardError (Join-Path $root 'relay.stderr')
  $api = Start-Process $serverExe -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $root 'api.stdout') -RedirectStandardError (Join-Path $root 'api.stderr')
  $healthy = $false
  for ($i=0; $i -lt 30; $i++) {
    try {
      $health = Invoke-RestMethod "$env:LANORA_QA_API/api/v1/health" -TimeoutSec 2
      if ($health.status -eq 'ok' -and $health.service -eq 'lanora-api') { $healthy = $true; break }
    } catch {}
    if ($relay.HasExited -or $api.HasExited) { throw 'Disposable local API or relay process failed before desktop launch' }
    Start-Sleep -Milliseconds 300
  }
  if (!$healthy) { throw 'Released API fixture failed its health check' }
  $headers = @{ Authorization = "Bearer $env:LANORA_ADMIN_TOKEN" }
  $null = Invoke-RestMethod "$env:LANORA_QA_API/api/v1/admin/player-auth" -Headers $headers `
      -Method Patch -ContentType 'application/json' -Body '{"playerAuth":"passwordless"}' -TimeoutSec 3
  $mode = Invoke-RestMethod "$env:LANORA_QA_API/api/v1/connection-info" -TimeoutSec 3
  if ($mode.playerAuth -ne 'passwordless') { throw 'Released API fixture did not select passwordless' }
  $relayUp = $false
  for ($i=0; $i -lt 20; $i++) {
    $tcp = [Net.Sockets.TcpClient]::new()
    try { $tcp.Connect('127.0.0.1',18469); $relayUp = $true; break } catch {}
    finally { $tcp.Dispose() }
    if ($relay.HasExited) { throw 'Disposable EasyTier relay exited' }
    Start-Sleep -Milliseconds 300
  }
  if (!$relayUp) { throw 'Disposable EasyTier relay never opened its loopback TCP port' }
  Write-Host 'Disposable alpha.3-compatible passwordless API and EasyTier TCP relay are listening on loopback.'
  $desktop = Start-Process $appPath.FullName -PassThru
  $observation = Start-Job -ArgumentList $desktop.Id, $cli.FullName, $root -ScriptBlock {
    param([int]$DesktopId,[string]$Cli,[string]$Root)
    $processSeen=$false; $relayTcp=$false; $rpcListener=$false; $deviceSeen=$false; $adapterIpv4=$false
    $rpcResults=[Collections.Generic.HashSet[string]]::new()
    $until=[DateTime]::UtcNow.AddSeconds(82)
    $nextRpc=[DateTime]::UtcNow
    while ([DateTime]::UtcNow -lt $until) {
      $coreProcess = Get-CimInstance Win32_Process -Filter "ParentProcessId=$DesktopId AND Name='easytier-core.exe'" -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($coreProcess) {
        $processSeen=$true
        $rel = Get-NetTCPConnection -OwningProcess $coreProcess.ProcessId -RemotePort 18469 -State Established -ErrorAction SilentlyContinue
        if ($rel) { $relayTcp=$true }
        $rpc = Get-NetTCPConnection -OwningProcess $coreProcess.ProcessId -State Listen -ErrorAction SilentlyContinue |
          Where-Object { $_.LocalAddress -eq '127.0.0.1' } | Select-Object -First 1
        if ($rpc) {
          $rpcListener=$true
          if ([DateTime]::UtcNow -ge $nextRpc) {
            $nextRpc=[DateTime]::UtcNow.AddSeconds(12)
            $out=Join-Path $Root 'local-rpc.stdout'
            $err=Join-Path $Root 'local-rpc.stderr'
            try {
              $proc=Start-Process $Cli -ArgumentList @('-p',"127.0.0.1:$($rpc.LocalPort)",'-n','lanora-room','-o','json','node') -PassThru -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err
              if (!$proc.WaitForExit(3500)) {
                Stop-Process -Id $proc.Id -ErrorAction SilentlyContinue
                $null=$rpcResults.Add('timeout')
              } elseif ($proc.ExitCode -ne 0) { $null=$rpcResults.Add('nonzero_exit') }
              else {
                try {
                  $reply=Get-Content $out -Raw | ConvertFrom-Json -ErrorAction Stop
                  if ($reply.ipv4_addr -and $reply.ipv4_addr -notmatch '^0\.0\.0\.0(?:/|$)') { $null=$rpcResults.Add('ipv4_reported') }
                  else { $null=$rpcResults.Add('no_ipv4_reported') }
                } catch { $null=$rpcResults.Add('invalid_json') }
              }
            } catch { $null=$rpcResults.Add('failed_to_launch') }
            finally { Remove-Item $out,$err -ErrorAction SilentlyContinue }
          }
        }
      }
      $adapter = Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue |
        Where-Object { $_.InterfaceDescription -match 'EasyTier|LANORA|Wintun' }
      if ($adapter) {
        $deviceSeen=$true
        foreach ($item in $adapter) {
          $addresses=Get-NetIPAddress -InterfaceIndex $item.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
          if ($addresses | Where-Object { $_.IPAddress -notmatch '^169\.254\.' }) { $adapterIpv4=$true }
        }
      }
      @{ childSeen=$processSeen; relayTcpEstablished=$relayTcp; localRpcListenerSeen=$rpcListener; rpcResults=@($rpcResults);
        wTunAdapterSeen=$deviceSeen; wTunIpv4Seen=$adapterIpv4 } |
        ConvertTo-Json -Compress | Set-Content (Join-Path $Root 'observed.json')
      Start-Sleep -Seconds 2
    }
  }
  & node (Join-Path $root 'native-windows-ip.cjs')
  $browserCode = $LASTEXITCODE
  if (Test-Path $env:LANORA_QA_NATIVE_RESULT) {
    $result = Get-Content $env:LANORA_QA_NATIVE_RESULT -Raw | ConvertFrom-Json
    if ($result.ip) {
      $nativeIp = Get-NetIPAddress -IPAddress $result.ip -AddressFamily IPv4 -ErrorAction SilentlyContinue
      if (!$nativeIp) { throw 'Application reported a virtual IP absent from the actual Windows IPv4 adapters' }
      Write-Host 'Actual Windows IPv4 adapter confirmed the same virtual IP shown by the app.'
    }
  }
  $summary = Join-Path $root 'observed.json'
  if (Test-Path $summary) { Write-Host "Redacted native observer: $(Get-Content $summary -Raw)" }
  if ($browserCode -ne 0) { throw 'Installed LANORA network smoke failed; see redacted stage evidence.' }
} finally {
  if ($observation) {
    Stop-Job $observation -ErrorAction SilentlyContinue
    Remove-Job $observation -Force -ErrorAction SilentlyContinue
  }
  if ($desktop -and !$desktop.HasExited) {
    if (!$desktop.CloseMainWindow() -or !$desktop.WaitForExit(10000)) { Stop-Process -Id $desktop.Id -ErrorAction SilentlyContinue }
  }
  foreach ($id in @($api, $relay)) {
    if ($id -and !$id.HasExited) { Stop-Process -Id $id.Id -ErrorAction SilentlyContinue }
  }
}
