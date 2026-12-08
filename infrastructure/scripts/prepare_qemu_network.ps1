#Requires -Version 7

#
# Sets up what the QEMU VMs need on the Windows host and only an administrator
# can: a TAP adapter per VM, with the host's end of the link and a route to the
# VM, and the SMB share that carries ../provisioning into the controller VM.
#
# The Vagrantfile runs this script whenever an adapter or the share is missing
# and passes the values from configuration/machines.rb. The script asks for
# administrator rights once; running it again changes only what is missing.
#

param(
    # Base64 of the JSON array of the VMs' networks, each with TapAdapter,
    # HostAddress and GuestAddress.
    [Parameter(Mandatory)] [string] $Networks,
    [Parameter(Mandatory)] [string] $ShareName,
    [Parameter(Mandatory)] [string] $ShareAccount,
    [Parameter(Mandatory)] [string] $SharePath,
    [Parameter(Mandatory)] [string] $CredentialPath,
    [Parameter(Mandatory)] [string] $ToolDirectory,
    [string] $OutputPath = '',
    [switch] $Elevated
)

$ErrorActionPreference = 'Stop'

# tap-windows6 publishes no checksums, so we are pinning the SHA-256 of the
# release asset; its driver is attestation-signed by Microsoft and comes with
# devcon.exe, which creates the adapters.
$tapDriver = @{
    Url = 'https://github.com/OpenVPN/tap-windows6/releases/download/9.27.0/dist.win10.zip'
    Sha256 = '36e2609b7ceefedcb978ce5c48caf9e0e5af83423717c4e2e3c1d7ebca8f62a5'
}

# The elevated window closes with the script, so its output reaches Vagrant
# through a file.
if (-not $Elevated) {
    $OutputPath = Join-Path ([IO.Path]::GetTempPath()) "minecraft_server_qemu_network_$PID.txt"
    $arguments = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"",
        '-Networks', $Networks,
        '-ShareName', $ShareName,
        '-ShareAccount', $ShareAccount,
        '-SharePath', "`"$SharePath`"",
        '-CredentialPath', "`"$CredentialPath`"",
        '-ToolDirectory', "`"$ToolDirectory`"",
        '-OutputPath', "`"$OutputPath`"",
        '-Elevated'
    )
    try {
        $process = Start-Process (Get-Process -Id $PID).Path $arguments -Verb RunAs -Wait -PassThru
        $exitCode = $process.ExitCode
    } catch {
        $Host.UI.WriteErrorLine("The administrator part did not run: $_")
        $exitCode = 1
    }
    if (Test-Path $OutputPath) {
        Get-Content $OutputPath
        Remove-Item $OutputPath
    }
    exit $exitCode
}

Start-Transcript -Path $OutputPath -UseMinimalHeader | Out-Null
try {

    # $ErrorActionPreference does not cover native commands.
    function Invoke-Native {
        & $args[0] @($args | Select-Object -Skip 1) | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "$args failed with exit code $LASTEXITCODE" }
    }

    $devcon = Join-Path $ToolDirectory 'tap-windows6-9.27.0\dist.win10\amd64\devcon.exe'
    if (-not (Test-Path $devcon)) {
        Write-Host 'Downloading the TAP driver...' -ForegroundColor Blue
        $zip = Join-Path ([IO.Path]::GetTempPath()) 'tap-windows6-9.27.0-dist.win10.zip'
        Invoke-Native curl.exe --silent --show-error --location --fail --output $zip $tapDriver.Url
        $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
        if ($hash -ne $tapDriver.Sha256) {
            Remove-Item $zip
            throw "SHA-256 of the TAP driver is $hash, expected $($tapDriver.Sha256)"
        }
        Expand-Archive $zip -DestinationPath (Join-Path $ToolDirectory 'tap-windows6-9.27.0') -Force
        Remove-Item $zip
        if (-not (Test-Path $devcon)) { throw "The TAP driver has no $devcon" }
    }
    $infFile = Join-Path (Split-Path $devcon) 'OemVista.inf'

    foreach ($virtualMachine in ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Networks)) | ConvertFrom-Json)) {

        $name = $virtualMachine.TapAdapter
        Write-Host "Preparing the TAP adapter '$name'..." -ForegroundColor Blue

        # Windows keeps an address active on one adapter only.
        $holder = Get-NetIPAddress -IPAddress $virtualMachine.HostAddress -ErrorAction SilentlyContinue |
            Where-Object InterfaceAlias -ne $name
        if ($holder) { throw "$($virtualMachine.HostAddress) is already held by '$($holder.InterfaceAlias)'" }

        if (-not (Get-NetAdapter -Name $name -IncludeHidden -ErrorAction SilentlyContinue)) {
            $before = @(Get-NetAdapter -IncludeHidden |
                Where-Object InterfaceDescription -like 'TAP-Windows Adapter V9*' | ForEach-Object InterfaceGuid)
            Invoke-Native $devcon install $infFile 'root\tap0901'
            $created = $null
            foreach ($attempt in 1..20) {
                $created = Get-NetAdapter -IncludeHidden |
                    Where-Object { $_.InterfaceDescription -like 'TAP-Windows Adapter V9*' -and $_.InterfaceGuid -notin $before } |
                    Select-Object -First 1
                if ($created) { break }
                Start-Sleep -Milliseconds 500
            }
            if (-not $created) { throw "devcon created no TAP adapter for '$name'" }
            Rename-NetAdapter -Name $created.Name -NewName $name
        }

        # A TAP adapter counts as disconnected while no VM holds it, which would
        # drop its address and route; MediaStatus 1 keeps it connected.
        if ((Get-NetAdapterAdvancedProperty -Name $name -RegistryKeyword MediaStatus).RegistryValue -notcontains '1') {
            Set-NetAdapterAdvancedProperty -Name $name -RegistryKeyword MediaStatus -RegistryValue 1
        }

        $index = (Get-NetAdapter -Name $name).ifIndex
        if (-not (Get-NetIPAddress -InterfaceIndex $index -IPAddress $virtualMachine.HostAddress -ErrorAction SilentlyContinue)) {
            Invoke-Native netsh interface ipv4 set address name="$index" static $virtualMachine.HostAddress 255.255.255.255
        }

        # Forwarding on each VM's adapter lets the VMs reach each other: a guest
        # sends the rest of 10.0.0.0/24 to the host, which routes it on.
        foreach ($store in @{ Netsh = 'persistent'; PolicyStore = 'PersistentStore' }, @{ Netsh = 'active'; PolicyStore = 'ActiveStore' }) {
            $ipInterface = Get-NetIPInterface -InterfaceIndex $index -AddressFamily IPv4 -PolicyStore $store.PolicyStore -ErrorAction SilentlyContinue
            if ($ipInterface.Forwarding -ne 'Enabled') {
                Invoke-Native netsh interface ipv4 set interface "$index" forwarding=enabled "store=$($store.Netsh)"
            }
        }
        if (-not (Get-NetRoute -DestinationPrefix "$($virtualMachine.GuestAddress)/32" -InterfaceIndex $index -ErrorAction SilentlyContinue)) {
            Invoke-Native netsh interface ipv4 add route "$($virtualMachine.GuestAddress)/32" "$index" store=persistent
        }

        Write-Host "'$name' holds $($virtualMachine.HostAddress)/32 and routes to $($virtualMachine.GuestAddress)." -ForegroundColor Green
    }

    Write-Host "Preparing the SMB share '$ShareName'..." -ForegroundColor Blue

    # The controller reaches the share at the host's loopback through QEMU's
    # user-mode network (10.0.2.2), so no firewall rule is needed. A local
    # account of its own with a random password keeps the share away from the
    # signed-in user's credentials; a lost credential file gets a new password.
    $account = Get-LocalUser -Name $ShareAccount -ErrorAction SilentlyContinue
    if (-not $account -or -not (Test-Path $CredentialPath)) {
        $password = [Security.Cryptography.RandomNumberGenerator]::GetString(
            [char[]] 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789', 32)
        $securePassword = ConvertTo-SecureString $password -AsPlainText -Force
        if ($account) {
            Set-LocalUser -Name $ShareAccount -Password $securePassword
        } else {
            New-LocalUser -Name $ShareAccount -Password $securePassword -PasswordNeverExpires -UserMayNotChangePassword `
                -AccountNeverExpires -Description 'SMB share of minecraft_server provisioning' | Out-Null
        }
        New-Item -ItemType Directory -Path (Split-Path $CredentialPath) -Force | Out-Null
        Set-Content -Path $CredentialPath -Encoding utf8NoBOM -Value @(
            "username=$ShareAccount"
            "password=$password"
            "domain=$env:COMPUTERNAME"
        )
        Write-Host "Set the password of '$ShareAccount' and wrote it to '$CredentialPath'." -ForegroundColor Green
    }

    # The share follows the checkout that runs Vagrant.
    $share = Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue
    if ($share -and $share.Path -ne $SharePath) {
        Remove-SmbShare -Name $ShareName -Force
        $share = $null
    }
    if (-not $share) {
        New-SmbShare -Name $ShareName -Path $SharePath -FullAccess "$env:COMPUTERNAME\$ShareAccount" | Out-Null
    }
    Invoke-Native icacls $SharePath /grant:r "$($env:COMPUTERNAME)\$($ShareAccount):(OI)(CI)M"
    Write-Host "'\\$env:COMPUTERNAME\$ShareName' shares '$SharePath' with '$ShareAccount'." -ForegroundColor Green

} catch {
    Write-Host $_ -ForegroundColor Red
    Stop-Transcript | Out-Null
    exit 1
}
Stop-Transcript | Out-Null
exit 0
