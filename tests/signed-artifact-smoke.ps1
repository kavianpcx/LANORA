$ErrorActionPreference='Stop'
$repository='kavianpcx/LANORA'
$runID=48550026707
$stageHead='4c0ad2426cb49c7c89017017cbb538a3d5d2d626'
$run=gh api "repos/$repository/actions/runs/$runID" | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or $run.head_sha -ne $stageHead -or $run.repository.full_name -ne $repository) { throw 'Signed stage run provenance mismatch' }

$installerName='lanora-windows-x64-prerelease'
$signatureName='lanora-windows-x64-updater-signature'
$desired=@($installerName,$signatureName)
$until=[DateTime]::UtcNow.AddMinutes(12)
do {
  $manifest=gh api "repos/$repository/actions/runs/$runID/artifacts?per_page=50" | ConvertFrom-Json
  if ($LASTEXITCODE -ne 0) { throw 'Artifact inventory API failed' }
  $archives=@($manifest.artifacts | Where-Object { !$_.expired -and $_.name -in $desired })
  if ($archives.Count -eq 2) { break }
  $run=gh api "repos/$repository/actions/runs/$runID" | ConvertFrom-Json
  if ($run.status -eq 'completed') { throw 'Signed stage ended without both Windows artifacts' }
  Start-Sleep -Seconds 15
} while ([DateTime]::UtcNow -lt $until)
if ($archives.Count -ne 2) { throw 'Timed out awaiting signed stage artifact upload' }
$root=Join-Path $env:RUNNER_TEMP 'LANORA-Signed-Stage'
$null=New-Item $root -ItemType Directory -Force
foreach($archive in $archives){
  if ($archive.digest -notmatch '^sha256:([a-f0-9]{64})$') { throw 'Missing archived artifact SHA-256 metadata' }
  $expected=$Matches[1]
  $store=Join-Path $root $archive.name
  $zip="$store.zip"
  # curl strips Authorization on a cross-host redirect; never use --location-trusted.
  & curl.exe --fail --silent --show-error --location -H "Authorization: Bearer $env:GH_TOKEN" -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$repository/actions/artifacts/$($archive.id)/zip" -o $zip
  if($LASTEXITCODE -ne 0 -or (Get-FileHash $zip -Algorithm SHA256).Hash -ne $expected){ throw "Artifact ZIP checksum mismatch for $($archive.name)" }
  Expand-Archive $zip -DestinationPath $store
  Write-Host "Verified GitHub stage ZIP $($archive.name); ID=$($archive.id); SHA256=$expected"
}
$exe=@(Get-ChildItem (Join-Path $root $installerName) -Recurse -Filter '*0.3.0-alpha.4*x64-setup.exe' -File)
if($exe.Count -ne 1){throw 'Expected exactly one staged alpha.4 Windows installer'}
$installer=$exe[0]
$signature=@(Get-ChildItem (Join-Path $root $signatureName) -Recurse -Filter "$($installer.Name).sig" -File)
if($signature.Count -ne 1){throw 'Expected matching Tauri updater signature file'}
foreach($f in @($installer,$signature[0])){
  $hash=(Get-FileHash $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
  $sumFile="$($f.FullName).sha256"
  $expectedLine="$hash  $($f.Name)"
  if (!(Test-Path $sumFile) -or (Get-Content $sumFile -Raw).Trim() -ne $expectedLine) { throw 'Stage per-file checksum mismatch' }
  Write-Host "Verified staged file: $expectedLine"
}
Write-Host "Stage run=$runID; workflow head=$stageHead; installer=$($installer.Name)"
"LANORA_QA_INSTALLER=$($installer.FullName)" >> $env:GITHUB_ENV
