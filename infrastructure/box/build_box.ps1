#Requires -Version 7

#
# Builds the base box with Packer and packs it for vagrant-qemu as
# .local/boxes/minecraft-server-debian-13-amd64-<UTC date>.box, with its SHA-256
# beside it (docs/practice_environment.md → Base Box).
#
# We are packing the box ourselves, because Packer's vagrant post-processor
# turns the qemu builder's accelerator into a libvirt driver and refuses whpx.
# vagrant-qemu reads vagrant-libvirt's format: a qcow2 box.img and a
# metadata.json with the provider "libvirt".
#
# @see https://github.com/hashicorp/packer-plugin-vagrant/blob/main/post-processor/vagrant/libvirt.go
#
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$name = "minecraft-server-debian-13-amd64-$((Get-Date).ToUniversalTime().ToString('yyyy-MM-dd'))"
$boxes = Join-Path $PSScriptRoot '..\..\.local\boxes' | Resolve-Path -ErrorAction SilentlyContinue
if (-not $boxes) {
    $boxes = New-Item -ItemType Directory -Force (Join-Path $PSScriptRoot '..\..\.local\boxes')
}
$boxFile = Join-Path $boxes "$name.box"
$sidecar = Join-Path $boxes "$name.sha256"
if ((Test-Path $boxFile) -or (Test-Path $sidecar)) { throw "$name already exists; move or remove it first" }

foreach ($command in 'packer', 'qemu-img', 'qemu-system-x86_64', 'vagrant') {
    if (-not (Get-Command $command -CommandType Application -ErrorAction SilentlyContinue)) {
        throw "No $command on PATH; set up the host as docs/practice_environment.md describes"
    }
}

# The box carries the insecure keys of the Vagrant that starts it, which
# replaces them at the first `vagrant up`.
$vagrant = Split-Path (Split-Path (Get-Command vagrant -CommandType Application).Source)
$keys = Resolve-Path (Join-Path $vagrant 'embedded\gems\gems\vagrant-*\keys\vagrant.pub.*') -ErrorAction SilentlyContinue |
    ForEach-Object { (Get-Content $_ -Raw).Trim() }
if (-not $keys) { throw "No insecure public keys found in the Vagrant installation at $vagrant" }

$keyFile = Join-Path ([IO.Path]::GetTempPath()) "minecraft_server_vagrant_keys_$PID"
Set-Content $keyFile -Value $keys -Encoding utf8NoBOM

$output = Join-Path $PSScriptRoot 'output'
Remove-Item $output -Recurse -Force -ErrorAction SilentlyContinue

packer init .
if ($LASTEXITCODE -ne 0) { throw "packer init failed with exit code $LASTEXITCODE" }
packer build -var "vagrant_public_keys_file=$keyFile" -var "output_directory=$output" .
$exitCode = $LASTEXITCODE
Remove-Item $keyFile
if ($exitCode -ne 0) { throw "packer build failed with exit code $exitCode" }

$image = Join-Path $output 'box.img'
qemu-img check $image
if ($LASTEXITCODE -ne 0) { throw "qemu-img check found problems in $image" }
$info = qemu-img info --output=json $image | ConvertFrom-Json
if ($info.format -ne 'qcow2') { throw "$image is $($info.format), not qcow2" }

[ordered]@{
    provider = 'libvirt'
    format = 'qcow2'
    virtual_size = [int][math]::Ceiling($info.'virtual-size' / 1GB)
} | ConvertTo-Json | Set-Content (Join-Path $output 'metadata.json') -Encoding utf8NoBOM
Set-Content (Join-Path $output 'Vagrantfile') -Encoding utf8NoBOM -Value @(
    '# The settings live in infrastructure/Vagrantfile of minecraft_server.'
    'Vagrant.configure("2") do |config|'
    'end'
)

# zstd makes the box about a quarter smaller than gzip, and Vagrant's bundled
# bsdtar unpacks it. A window of 2^27 bytes is the largest bsdtar accepts. A
# fixed mtime keeps the archive independent of when it was packed.
tar.exe -cf $boxFile --zstd --options 'zstd:compression-level=19,zstd:threads=0,zstd:long=27' `
    --mtime "$($name.Substring($name.Length - 10)) 00:00:00 UTC" -C $output metadata.json Vagrantfile box.img
if ($LASTEXITCODE -ne 0) { throw "Packing $boxFile failed" }
Remove-Item $output -Recurse -Force

$hash = (Get-FileHash $boxFile -Algorithm SHA256).Hash.ToLower()
Set-Content $sidecar -Encoding utf8NoBOM -Value "$hash  $name.box"
Write-Host ("{0}: {1:N2} GB, sha256 {2}" -f $name, ((Get-Item $boxFile).Length / 1GB), $hash) -ForegroundColor Green
