$ErrorActionPreference='Stop'
$root=Join-Path $env:RUNNER_TEMP 'LANORA-Windows-Relay-Control'
$null=New-Item $root -ItemType Directory -Force
$setup=Join-Path $root 'LANORA-Setup.exe'
$dest=Join-Path $root 'install'
$uri='https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe'
& curl.exe --fail --location --retry 3 $uri -o $setup
if ((Get-FileHash $setup -Algorithm SHA256).Hash -ne '8f21ece56d7ceb219b7a5157554b217261daf9e66dde902efe57fb103428cf98') { throw 'Exact alpha.3 SHA-256 mismatch' }
$install=Start-Process $setup -ArgumentList '/S',"/D=$dest" -Wait -PassThru
if ($install.ExitCode -ne 0) { throw 'Installer failed' }
$core=(Get-ChildItem $dest -Recurse -Filter easytier-core.exe -File | Select-Object -First 1).FullName
$cli=(Get-ChildItem $dest -Recurse -Filter easytier-cli.exe -File | Select-Object -First 1).FullName
if (!$core -or !$cli) { throw 'No exact bundled binaries' }
& $core --version
$nic=(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.IPv4Address } | Select-Object -First 1).IPv4Address.IPAddress | Select-Object -First 1
if ($nic -and $nic -notmatch '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)') { $nic=$null }
if (!$nic) { Write-Host 'No RFC1918 IPv4 on the runner; skipping private-NIC control.' }

function New-EasyTierProcess([string]$Config, [string]$Label, [int]$RpcPort) {
  $cfg=Join-Path $root "$Label.toml"
  Set-Content $cfg $Config -Encoding utf8NoBOM
  $psi=[Diagnostics.ProcessStartInfo]::new($core)
  $psi.UseShellExecute=$false
  $psi.CreateNoWindow=$true
  $psi.WorkingDirectory=(Split-Path $core)
  $psi.RedirectStandardOutput=$true
  $psi.RedirectStandardError=$true
  $psi.RedirectStandardInput=$true
  foreach($arg in @('--config-file',$cfg,'--disable-env-parsing','--rpc-portal',"127.0.0.1:$RpcPort")){$psi.ArgumentList.Add($arg)}
  $p=[Diagnostics.Process]::Start($psi)
  $p.StandardInput.Close()
  [pscustomobject]@{Proc=$p;Out=$p.StandardOutput.ReadToEndAsync();Err=$p.StandardError.ReadToEndAsync();Config=$cfg}
}
function Read-Rpc([string]$Name,[int]$RpcPort,[string]$Action) {
  $file=Join-Path $root "rpc-$RpcPort-$Action.out"
  $stderr=Join-Path $root "rpc-$RpcPort-$Action.err"
  try {
    $cmd=Start-Process $cli -ArgumentList @('-p',"127.0.0.1:$RpcPort",'-n',$Name,'-o','json',$Action) -PassThru -WindowStyle Hidden -RedirectStandardOutput $file -RedirectStandardError $stderr
    if (!$cmd.WaitForExit(3000)) { Stop-Process -Id $cmd.Id -ErrorAction SilentlyContinue; return }
    if ($cmd.ExitCode -eq 0) { return (Get-Content $file -Raw | ConvertFrom-Json -NoEnumerate) }
  } catch {} finally { Remove-Item $file,$stderr -ErrorAction SilentlyContinue }
}
function Stop-EasyTier($Handle) {
  if (!$Handle) {return}
  if (!$Handle.Proc.HasExited) { $Handle.Proc.Kill() }
  $Handle.Proc.WaitForExit()
  Remove-Item $Handle.Config -ErrorAction SilentlyContinue
}
$seq=0
foreach ($net in @(@{Label='loopback';Addr='127.0.0.1'},@{Label='private-nic';Addr=$nic})) {
  if (!$net.Addr) { continue }
  $seq++
  $network='lanora-'+[guid]::NewGuid().ToString('N')
  $networkSecret=[Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
  $relaySecret=[Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
  $relayPort=18483+$seq
  $relayRpc=18488+$seq
  $relay=$null
  # The control HTTP API remains bound to loopback; the relay binds only the selected isolated interface.
  try {
    $relay=New-EasyTierProcess -Label "relay-$seq" -RpcPort $relayRpc -Config @"
instance_name = "qa-relay"
listeners = ["tcp://$($net.Addr):$relayPort"]
stun_servers = []
stun_servers_v6 = []
[network_identity]
network_name = "lanora-qa-relay-control"
network_secret = "$relaySecret"
[flags]
no_tun = true
relay_network_whitelist = "lanora-*"
"@
    $ready=$false
    for($i=0;$i -lt 15;$i++){
      $link=Get-NetTCPConnection -OwningProcess $relay.Proc.Id -State Listen -LocalPort $relayPort -ErrorAction SilentlyContinue
      if($link){$ready=$true;break}
      if($relay.Proc.HasExited){break}
      Start-Sleep -Milliseconds 400
    }
    Write-Host "Relay fixture started for $($net.Label): $ready"
    if(!$ready){continue}
    foreach($t in @(@{Label='no-tun';Value='true'},@{Label='native-tun';Value='false'})){
      $client=$null
      $rpcPort=18491
      try {
        $client=New-EasyTierProcess -Label "client-$seq-$($t.Label)" -RpcPort $rpcPort -Config @"
instance_name = "lanora-room"
dhcp = true
listeners = []
stun_servers = []
stun_servers_v6 = []
[[peer]]
uri = "tcp://$($net.Addr):$relayPort"
[network_identity]
network_name = "$network"
network_secret = "$networkSecret"
[flags]
enable_encryption = true
enable_exit_node = false
no_tun = $($t.Value)
"@
        $tcp=$false; $node=$null; $ipv4=$false; $os=$false
        $deadline=[DateTime]::UtcNow.AddSeconds(22)
        while (!$client.Proc.HasExited -and [DateTime]::UtcNow -lt $deadline) {
          $tcp = $tcp -or [bool](Get-NetTCPConnection -OwningProcess $client.Proc.Id -State Established -RemotePort $relayPort -ErrorAction SilentlyContinue)
          $node=Read-Rpc -Name 'lanora-room' -RpcPort $rpcPort -Action 'node'
          $ip=([string]$node.ipv4_addr).Split('/')[0]
          $ipv4=$ip -match '^\d{1,3}(?:\.\d{1,3}){3}$' -and $ip -ne '0.0.0.0'
          if ($ipv4) { $os=[bool](Get-NetIPAddress -IPAddress $ip -AddressFamily IPv4 -ErrorAction SilentlyContinue) }
          if ($ipv4 -and ($os -or $t.Value -eq 'true')) { break }
          Start-Sleep -Milliseconds 500
        }
        $relayPeers=Read-Rpc -Name 'qa-relay' -RpcPort $relayRpc -Action 'peer'
        $peers=if($null -eq $relayPeers){$null}else{@($relayPeers).Count}
        $exit=if($client.Proc.HasExited){$client.Proc.ExitCode}else{$null}
        Stop-EasyTier $client
        $messages=$client.Out.GetAwaiter().GetResult()+"`n"+$client.Err.GetAwaiter().GetResult()
        $diag=@(
          if($messages -match '(?i)access is denied|access denied|permission denied|not elevated|administrator privileges'){'permission'}
          if($messages -match '(?i)no signature|signer .*not match|embedded signature|0x800b010[09]'){'signature'}
          if($messages -match '(?i)wintun|create tun|tun device'){'wintun_or_adapter'}
          if($messages -match '(?i)connection refused|10061|unable to connect'){'connection_refused'}
          if($messages -match '(?i)network unreachable|10051|network.*unreachable'){'network_unreachable'}
          if($messages -match '(?i)panic|backtrace'){'panic'}
        )
        Write-Host ('Windows bundled control: '+(@{fixture=$net.Label;mode=$t.Label;clientTcp=$tcp;relayPeerRows=$peers;rpc=[bool]$node;ipv4Reported=$ipv4;windowsAdapterIpv4=$os;prematureExit=$exit;categories=$diag}|ConvertTo-Json -Compress))
      } finally { Stop-EasyTier $client }
    }
  } finally { Stop-EasyTier $relay }
}
