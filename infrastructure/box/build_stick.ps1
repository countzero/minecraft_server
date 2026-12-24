#Requires -Version 7

#
# Builds the image of the box's install stick as .local/sticks/minecraft-<netinst
# image>: the netinst image pinned in debian-13-amd64.pkr.hcl with
# stick/preseed.cfg, http/shared.cfg, the Wi-Fi and the password of `ansible`
# from .env, and the Windows public key appended to both installer initrds
# (docs/operations.md → *Installing the Box*). Rufus writes it in ISO mode as
# GPT for UEFI (non CSM), as the box's firmware starts it in UEFI mode only that
# way.
#
# The work runs in a debian:trixie container, which gets its files with
# `docker cp` rather than a bind mount, as the Docker daemon may run in a VM that
# sees no host folder. The secrets reach it through the environment, never a
# command line.
#
param(
    [string]$EnvFile = (Join-Path $PSScriptRoot '..\provisioning\.env')
)
$ErrorActionPreference = 'Stop'
$EnvFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($EnvFile)
Set-Location $PSScriptRoot

if (-not (Test-Path $EnvFile -PathType Leaf)) {
    throw "No $EnvFile; copy .env.example beside it and fill in the BOX_* keys"
}
$values = @{}
foreach ($line in Get-Content $EnvFile) {
    if ($line -match '^([A-Z_]+)=(.*)$') { $values[$Matches[1]] = $Matches[2] }
}
$limits = [ordered]@{ BOX_WIFI_SSID = 1, 32; BOX_WIFI_PASSPHRASE = 8, 63; BOX_ANSIBLE_PASSWORD = 1, [int]::MaxValue }
foreach ($key in $limits.Keys) {
    $value = $values[$key]
    $min, $max = $limits[$key]
    if (-not $value) { throw "$key is empty in $EnvFile" }
    if ($value -notmatch '^[A-Za-z0-9._~+/@,:=-]+$') { throw "$key holds a character outside .env's subset (.env.example)" }
    if ($value.Length -lt $min) { throw "$key must be at least $min characters long" }
    if ($value.Length -gt $max) { throw "$key must be at most $max characters long" }
}

$publicKey = Join-Path $HOME '.ssh\id_ed25519.pub'
if (-not (Test-Path $publicKey)) { throw "No $publicKey to log in to the box with" }

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'No docker on PATH' }
docker version --format '{{.Server.Version}}' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'The Docker daemon does not answer; start it first' }

$packerTemplate = Get-Content 'debian-13-amd64.pkr.hcl' -Raw
$urls = [regex]::Matches($packerTemplate, 'https://\S+?\.iso') | ForEach-Object Value
$checksum = [regex]::Match($packerTemplate, 'iso_checksum[\s\S]*?"sha256:([0-9a-f]{64})"').Groups[1].Value
if (-not $urls -or -not $checksum) { throw 'No netinst image or checksum found in debian-13-amd64.pkr.hcl' }
$isoName = Split-Path $urls[0] -Leaf

$sticks = Join-Path $PSScriptRoot '..\..\.local\sticks'
New-Item -ItemType Directory -Force $sticks | Out-Null
$sticks = Resolve-Path $sticks
$iso = Join-Path $sticks $isoName
$output = Join-Path $sticks "minecraft-$isoName"

if (-not (Test-Path $iso)) {
    foreach ($url in $urls) {
        try {
            Invoke-WebRequest $url -OutFile "$iso.part"
            Move-Item "$iso.part" $iso
            break
        } catch {
            Write-Warning "Downloading $url failed: $_"
        }
    }
    if (-not (Test-Path $iso)) { throw "No source of $isoName answered" }
}
if ((Get-FileHash $iso -Algorithm SHA256).Hash.ToLower() -ne $checksum) {
    Remove-Item $iso
    throw "$isoName does not match the checksum in debian-13-amd64.pkr.hcl and was removed"
}

$staging = Join-Path ([IO.Path]::GetTempPath()) "minecraft_server_stick_$PID"
New-Item -ItemType Directory $staging | Out-Null
$container = "minecraft-server-stick-$PID"
try {
    Copy-Item 'stick\preseed.cfg', 'stick\repack_image.sh', 'http\shared.cfg' $staging
    Copy-Item $publicKey (Join-Path $staging 'authorized_keys')

    foreach ($key in $limits.Keys) { Set-Item "env:$key" $values[$key] }
    docker create --name $container --workdir /work `
        --env BOX_WIFI_SSID --env BOX_WIFI_PASSPHRASE --env BOX_ANSIBLE_PASSWORD `
        debian:trixie bash /work/repack_image.sh $isoName | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'docker create failed' }
    foreach ($key in $limits.Keys) { Remove-Item "env:$key" }

    docker cp "$staging\." "${container}:/work"
    if ($LASTEXITCODE -ne 0) { throw 'Copying the answer files into the container failed' }
    docker cp $iso "${container}:/work/$isoName"
    if ($LASTEXITCODE -ne 0) { throw "Copying $isoName into the container failed" }

    docker start --attach $container
    if ($LASTEXITCODE -ne 0) { throw 'Repacking the image failed' }

    Remove-Item $output -ErrorAction SilentlyContinue
    docker cp "${container}:/work/out.iso" $output
    if ($LASTEXITCODE -ne 0) { throw 'Copying the image out of the container failed' }
} finally {
    foreach ($key in $limits.Keys) { Remove-Item "env:$key" -ErrorAction SilentlyContinue }
    docker rm --force $container 2> $null | Out-Null
    Remove-Item $staging -Recurse -Force
}

Write-Host "$output holds the Wi-Fi passphrase; write it with Rufus in ISO mode as GPT for UEFI (non CSM) and wipe the stick after the install" -ForegroundColor Green
