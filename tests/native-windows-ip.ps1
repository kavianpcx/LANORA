$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
$elevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Host "Runner token privileges: Administrator=$elevated. Test starts the installed app with this same process token, without RunAs."

$root = Join-Path $env:RUNNER_TEMP 'LANORA-Native-QA'
New-Item $root -ItemType Directory -Force | Out-Null
$setup = Join-Path $root 'LANORA-Setup.exe'
if ($env:LANORA_QA_INSTALLER) {
  $setup=(Resolve-Path $env:LANORA_QA_INSTALLER).Path
  Write-Host "Candidate native installer SHA-256: $((Get-FileHash $setup -Algorithm SHA256).Hash.ToLowerInvariant())"
} else {
  $expected = '8f21ece56d7ceb219b7a5157554b217261daf9e66dde902efe57fb103428cf98'
  $installerUrl = 'https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe'
  & curl.exe --fail --location --retry 3 "$installerUrl" -o "$setup"
  if ($LASTEXITCODE -ne 0 -or (Get-FileHash $setup -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
    throw 'Published installer SHA-256 mismatch or download failed'
  }
  Write-Host "Exact published installer SHA-256: $expected"
}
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
$relayAddress='127.0.0.1'
if ($env:LANORA_QA_PRIVATE_RELAY -eq '1') {
  $candidateAddress=(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.IPv4Address } | Select-Object -First 1).IPv4Address.IPAddress | Select-Object -First 1
  if (!$candidateAddress -or $candidateAddress -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)') {
    throw 'Requested private relay fixture, but no RFC1918 Windows IPv4 was available'
  }
  $relayAddress=$candidateAddress
}
$env:LANORA_RELAY_PEER_URL = "tcp://${relayAddress}:18469"
Write-Host "Relay fixture uses $(if($relayAddress -eq '127.0.0.1'){'loopback'}else{'private Windows adapter'}); API and RPC stay on loopback."
$env:LANORA_ALLOWED_ORIGINS = 'tauri://localhost,http://tauri.localhost,https://tauri.localhost'
$env:LANORA_QA_CDP = 'http://127.0.0.1:18467'
$env:LANORA_QA_API = 'http://127.0.0.1:18468'
$env:LANORA_QA_NATIVE_RESULT = Join-Path $root 'native-result.json'
$env:LANORA_QA_READY_MARKER = Join-Path $root 'entered-network'
$env:LANORA_QA_RESULT_LABEL = if($env:LANORA_QA_INSTALLER){'Rebuilt candidate'}else{'Exact published'}
$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = '--remote-debugging-address=127.0.0.1 --remote-debugging-port=18467 --no-proxy-server'
$env:WEBVIEW2_USER_DATA_FOLDER = Join-Path $root 'WebView'
$relaySecret = [Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
$relayArgs = @('--no-tun', '--network-name', 'lanora-qa-relay-control', '--network-secret', $relaySecret,
  '--listeners', $env:LANORA_RELAY_PEER_URL, '--relay-network-whitelist', 'lanora-*')
$relay = $null
$api = $null
$desktop = $null
$observation = $null
$companionJob = $null
function Invoke-InstalledCoreProbe([string]$Label, [string]$Cwd, [int]$Port, $Network, [switch]$ExplicitRpc) {
  $cfg = Join-Path $root "synthetic-core-$Port.toml"
  if ($Network.networkName -notmatch '^lanora-[0-9a-f]{32}$' -or
      $Network.networkSecret -notmatch '^[0-9a-f]{64}$' -or
      $Network.peerUrl -ne $env:LANORA_RELAY_PEER_URL) { throw 'Synthetic fixture identity/relay did not match expected loopback shape' }
  $configText = @"
instance_name = "lanora-room"
dhcp = true
stun_servers = []
stun_servers_v6 = []
rpc_portal = "127.0.0.1:$Port"
listeners = []
exit_nodes = []

[[peer]]
uri = "$env:LANORA_RELAY_PEER_URL"

[network_identity]
network_name = "$($Network.networkName)"
network_secret = "$($Network.networkSecret)"

[flags]
enable_encryption = true
enable_exit_node = false
"@
  Set-Content -Path $cfg -Value $configText -Encoding utf8NoBOM
  $probe = $null
  try {
    $psi = [Diagnostics.ProcessStartInfo]::new($core.FullName)
    $psi.WorkingDirectory = $Cwd
    $psi.CreateNoWindow = $true
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    foreach ($arg in @('--config-file',$cfg,'--disable-env-parsing')) { $psi.ArgumentList.Add($arg) }
    if ($ExplicitRpc) { $psi.ArgumentList.Add('--rpc-portal'); $psi.ArgumentList.Add("127.0.0.1:$Port") }
    $probe = [Diagnostics.Process]::Start($psi)
    $probe.StandardInput.Close()
    $stdoutTask = $probe.StandardOutput.ReadToEndAsync()
    $stderrTask = $probe.StandardError.ReadToEndAsync()
    $rpcUp=$false; $relayConnected=$false; $wildcardDefault=$false
    $deadline=[DateTime]::UtcNow.AddSeconds(12)
    while (!$probe.HasExited -and [DateTime]::UtcNow -lt $deadline) {
      $cons = @(Get-NetTCPConnection -OwningProcess $probe.Id -ErrorAction SilentlyContinue)
      $rpcUp = $rpcUp -or [bool]($cons | Where-Object { $_.LocalPort -eq $Port -and $_.LocalAddress -eq '127.0.0.1' -and $_.State -eq 'Listen' })
      $wildcardDefault = $wildcardDefault -or [bool]($cons | Where-Object { $_.LocalPort -ge 15888 -and $_.LocalPort -le 15900 -and $_.LocalAddress -in @('0.0.0.0','::') -and $_.State -eq 'Listen' })
      $relayConnected = $relayConnected -or [bool]($cons | Where-Object { $_.RemotePort -eq 18469 -and $_.State -eq 'Established' })
      Start-Sleep -Milliseconds 750
    }
    $rpcStatus='not_sampled'; $adapterConfirmed=$false
    if ($rpcUp -and !$probe.HasExited) {
      $cliOut=Join-Path $root "synthetic-rpc-$Port.stdout"; $cliErr=Join-Path $root "synthetic-rpc-$Port.stderr"
      try {
        $call=Start-Process $cli.FullName -ArgumentList @('-p',"127.0.0.1:$Port",'-n','lanora-room','-o','json','node') -PassThru -WindowStyle Hidden -RedirectStandardOutput $cliOut -RedirectStandardError $cliErr
        if (!$call.WaitForExit(3500)) { Stop-Process -Id $call.Id -ErrorAction SilentlyContinue; $rpcStatus='timeout' }
        elseif ($call.ExitCode -ne 0) { $rpcStatus='nonzero_exit' }
        else {
          $view=Get-Content $cliOut -Raw | ConvertFrom-Json
          $ip=([string]$view.ipv4_addr).Split('/')[0]
          if ($ip -match '^\d{1,3}(?:\.\d{1,3}){3}$' -and $ip -ne '0.0.0.0') {
            $rpcStatus='ipv4_reported'
            $adapterConfirmed=[bool](Get-NetIPAddress -IPAddress $ip -AddressFamily IPv4 -ErrorAction SilentlyContinue)
          } else { $rpcStatus='no_ipv4_reported' }
        }
      } catch { $rpcStatus='sample_failed' }
      finally { Remove-Item $cliOut,$cliErr -ErrorAction SilentlyContinue }
    }
    $preCleanupExit=if($probe.HasExited){$probe.ExitCode}else{$null}
    if (!$probe.HasExited) { $probe.Kill() }
    $probe.WaitForExit()
    $messages = $stdoutTask.GetAwaiter().GetResult() + "`n" + $stderrTask.GetAwaiter().GetResult()
    $reasons = @(
      if ($messages -match '(?i)access is denied|access denied|permission denied|not elevated|administrator privileges') {'permission'}
      if ($messages -match '(?i)no signature|signer .*not match|embedded signature|0x800b010[09]') {'signature'}
      if ($messages -match '(?i)wintun|create tun|tun device') {'wintun_or_adapter'}
      if ($messages -match '(?i)unexpected argument|error:.*argument') {'argument'}
      if ($messages -match '(?i)failed to parse|invalid toml|TOML parse') {'config_parse'}
      if ($messages -match '(?i)address already in use|error 10048') {'bind_conflict'}
      if ($messages -match '(?i)panic|backtrace') {'panic'}
    )
    $evidence = @{label=$Label; rpcListen=$rpcUp; wildcardDefaultRpc=$wildcardDefault; relayTcp=$relayConnected; exitBeforeCleanup=$preCleanupExit; rpcStatus=$rpcStatus; adapterIpv4Confirmed=$adapterConfirmed; diagnostics=$reasons; hadOutput=[bool]$messages.Trim()} | ConvertTo-Json -Compress
    Write-Host "Redacted installed core probe: $evidence"
  } finally {
    if ($probe -and !$probe.HasExited) { $probe.Kill() }
    Remove-Item $cfg -ErrorAction SilentlyContinue
  }
}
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
    try { $tcp.Connect($relayAddress,18469); $relayUp = $true; break } catch {}
    finally { $tcp.Dispose() }
    if ($relay.HasExited) { throw 'Disposable EasyTier relay exited' }
    Start-Sleep -Milliseconds 300
  }
  if (!$relayUp) { throw 'Disposable EasyTier relay never opened its loopback TCP port' }
  Write-Host 'Disposable alpha.3-compatible passwordless API and EasyTier TCP relay are listening on loopback.'
  $desktop = Start-Process $appPath.FullName -PassThru
  if ($env:LANORA_QA_INSTALLER) {
    # Use a second approved fixture member, never a production identity.
    $body = @{ username='QA Companion'; deviceId=[guid]::NewGuid().ToString('N') } | ConvertTo-Json -Compress
    $join = Invoke-RestMethod "$env:LANORA_QA_API/api/v1/network/join" -Method Post -ContentType 'application/json' -Body $body -TimeoutSec 5
    $network=$join.network
    if ($network.networkName -notmatch '^lanora-[0-9a-f]{32}$' -or
        $network.networkSecret -notmatch '^[0-9a-f]{64}$' -or
        $network.peerUrl -ne $env:LANORA_RELAY_PEER_URL) { throw 'Candidate companion fixture received invalid network identity' }
    $companionConfig = Join-Path $root 'companion.toml'
    @"
instance_name = "qa-companion"
ipv4 = "10.126.126.253/24"
stun_servers = []
stun_servers_v6 = []
listeners = []

[[peer]]
uri = "$env:LANORA_RELAY_PEER_URL"

[network_identity]
network_name = "$($network.networkName)"
network_secret = "$($network.networkSecret)"

[flags]
enable_encryption = true
no_tun = true
"@ | Set-Content -Path $companionConfig -Encoding utf8NoBOM
    $companionJob = Start-Job -ArgumentList $core.FullName,$companionConfig,$env:LANORA_QA_READY_MARKER,$root -ScriptBlock {
      param($Core,$Config,$Marker,$Root)
      $until=[DateTime]::UtcNow.AddSeconds(35)
      while (!(Test-Path $Marker) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 400 }
      if (!(Test-Path $Marker)) { return }
      Start-Sleep -Seconds 42
      $proc=Start-Process $Core -ArgumentList @('--config-file',$Config,'--disable-env-parsing','--rpc-portal','127.0.0.1:18473') -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $Root 'companion.stdout') -RedirectStandardError (Join-Path $Root 'companion.stderr')
      Set-Content (Join-Path $Root 'companion.pid') $proc.Id
      $null=$proc.WaitForExit(35000)
    }
  }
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
  if ($browserCode -ne 0) {
    $syntheticNetwork = @{
      networkName='lanora-' + [guid]::NewGuid().ToString('N')
      networkSecret=[Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
      peerUrl=$env:LANORA_RELAY_PEER_URL
    }
    foreach ($case in @(
      @{label='repository-working-directory';cwd=(Get-Location).Path;port=18470;rpc=$false},
      @{label='bundled-resource-working-directory';cwd=$core.DirectoryName;port=18471;rpc=$false},
      @{label='bundled-resource-explicit-cli-rpc';cwd=$core.DirectoryName;port=18472;rpc=$true}
    )) {
      try { Invoke-InstalledCoreProbe -Label $case.label -Cwd $case.cwd -Port $case.port -Network $syntheticNetwork -ExplicitRpc:$case.rpc }
      catch { Write-Host "Synthetic direct probe failed at $($case.label): $($_.Exception.GetType().Name). No raw output emitted." }
    }
    throw 'Installed LANORA network smoke failed; see redacted stage evidence.'
  }
} finally {
  if ($companionJob) {
    Stop-Job $companionJob -ErrorAction SilentlyContinue
    Remove-Job $companionJob -Force -ErrorAction SilentlyContinue
    $companionPid=Join-Path $root 'companion.pid'
    if (Test-Path $companionPid) { Stop-Process -Id ([int](Get-Content $companionPid)) -ErrorAction SilentlyContinue }
    Remove-Item $companionConfig,(Join-Path $root 'companion.stdout'),(Join-Path $root 'companion.stderr') -ErrorAction SilentlyContinue
  }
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
