#!/usr/bin/env pwsh
# save-ssh-key.ps1
# Generates an SSH key pair (if needed) and installs it on a remote host.
#
# Usage:
#   .\save-ssh-key.ps1
#   .\save-ssh-key.ps1 root@192.168.1.1
#   .\save-ssh-key.ps1 root@192.168.1.1:2222
#   .\save-ssh-key.ps1 192.168.1.1
#   .\save-ssh-key.ps1 192.168.1.1:2222
#
# Default user: root
# Default port: 22

param(
    [string]$Target = "",
    [switch]$Debug
)

function Log { if ($Debug) { Write-Host $args } }

$User      = ""
$HostAddr  = ""
$Port      = ""
$UserExplicit = $false
$PortExplicit = $false

# Parse user@host:port / user@host / host:port / host
if ($Target -ne "") {
    # Whitespace inside the target means a malformed input (e.g. a mistyped subcommand); never save it as a host
    $Target = $Target.Trim()
    if ($Target -match '\s') {
        Write-Error "Invalid target format: $Target"
        Write-Host "Use: user@host:port | user@host | host:port | host (no spaces)"
        exit 1
    }
    if ($Target -match '^([^@]+)@([^:]+):(\d+)$') {
        $User     = $Matches[1]
        $HostAddr = $Matches[2]
        $Port     = $Matches[3]
        $UserExplicit = $true
        $PortExplicit = $true
    } elseif ($Target -match '^([^@]+)@([^:]+)$') {
        $User     = $Matches[1]
        $HostAddr = $Matches[2]
        $UserExplicit = $true
    } elseif ($Target -match '^([^:]+):(\d+)$') {
        $HostAddr = $Matches[1]
        $Port     = $Matches[2]
        $PortExplicit = $true
    } elseif ($Target -match '^([^:@]+)$') {
        $HostAddr = $Matches[1]
    } else {
        Write-Error "Invalid target format: $Target"
        Write-Host "Use: user@host:port | user@host | host:port | host"
        exit 1
    }
}

# Defaults
if ([string]::IsNullOrWhiteSpace($User)) {
    $User = "root"
}

if ([string]::IsNullOrWhiteSpace($Port)) {
    $Port = "22"
}

# Resolve SSH config alias: if HostAddr matches a Host alias, use its HostName/User/Port
$ResolvedFromAlias = $false
$ConfigPath = Join-Path $env:USERPROFILE ".ssh\config"
if (Test-Path $ConfigPath) {
    $ConfigContent = Get-Content $ConfigPath
    $_InAnyBlock = $false
    $IsTarget = $false
    $BlockHostName = ""
    $BlockUser = ""
    $BlockPort = ""
    $ResolvedHostName = ""
    $ResolvedUser = ""
    $ResolvedPort = ""
    foreach ($Line in $ConfigContent) {
        if ($Line -match '^\s*Host\s+(.+)$') {
            # Save previous target block's values before they get overwritten
            if ($IsTarget -and -not [string]::IsNullOrWhiteSpace($BlockHostName)) {
                $ResolvedHostName = $BlockHostName
                $ResolvedUser = $BlockUser
                $ResolvedPort = $BlockPort
                break
            }
            $IsTarget = $false
            foreach ($Alias in ($Matches[1].Trim() -split '\s+')) {
                if ($Alias -eq $HostAddr) {
                    $IsTarget = $true
                    break
                }
            }
            if ($IsTarget) {
                $BlockHostName = ""
                $BlockUser = ""
                $BlockPort = ""
            }
            $_InAnyBlock = $true
        } elseif ($_InAnyBlock -and $Line -match '^\s+\S') {
            if ($IsTarget) {
                if ($Line -match '^\s*HostName\s+(.+)$') { $BlockHostName = $Matches[1].Trim() }
                if ($Line -match '^\s*User\s+(.+)$')     { $BlockUser = $Matches[1].Trim() }
                if ($Line -match '^\s*Port\s+(.+)$')     { $BlockPort = $Matches[1].Trim() }
            }
        } else {
            $_InAnyBlock = $false
        }
    }
    # Also save if the LAST block was the target
    if ($IsTarget -and -not [string]::IsNullOrWhiteSpace($BlockHostName)) {
        $ResolvedHostName = $BlockHostName
        $ResolvedUser = $BlockUser
        $ResolvedPort = $BlockPort
    }
    if (-not [string]::IsNullOrWhiteSpace($ResolvedHostName)) {
        $HostAddr = $ResolvedHostName
        $ResolvedFromAlias = $true
        if (-not $UserExplicit -and -not [string]::IsNullOrWhiteSpace($ResolvedUser)) {
            $User = $ResolvedUser
        }
        if (-not $PortExplicit -and -not [string]::IsNullOrWhiteSpace($ResolvedPort)) {
            $Port = $ResolvedPort
        }
    }
}

if ([string]::IsNullOrWhiteSpace($HostAddr)) {
    $HostAddr = Read-Host "Remote host (IP or DNS)"
}

Log "Target: ${User}@${HostAddr}:${Port}"

# Ensure ssh tools are available
foreach ($cmd in @("ssh", "ssh-keygen")) {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
        Write-Error "Missing required command: $cmd`nInstall OpenSSH (Settings > Apps > Optional features > OpenSSH Client) or Git for Windows."
        exit 1
    }
}

# Key paths
$SshDir  = Join-Path $env:USERPROFILE ".ssh"
$KeyPath = Join-Path $SshDir "id_ed25519"
$PubPath = "$KeyPath.pub"
$RsaKeyPath = Join-Path $SshDir "id_rsa"
$RsaPubPath = "$RsaKeyPath.pub"

if (-not (Test-Path $SshDir)) {
    New-Item -ItemType Directory -Path $SshDir | Out-Null
}

# Generate ed25519 key if missing (default key)
if (-not (Test-Path $KeyPath) -or -not (Test-Path $PubPath)) {
    Log "No SSH key found. Generating: $KeyPath"
    ssh-keygen -t ed25519 -f $KeyPath -N '""' 2>$null
} else {
    Log "SSH key already exists: $KeyPath"
}

# Include legacy RSA host key support for older servers (additive — does not downgrade modern servers)
# UpdateHostKeys=no: Windows OpenSSH 9.x intermittently hangs during the host key update
# exchange with older sshd (e.g. Ubuntu 18.04 OpenSSH 7.6), leaving both sides idle forever
$SshOpts = @("-o", "HostKeyAlgorithms=+ssh-rsa", "-o", "PubkeyAcceptedAlgorithms=+ssh-rsa", "-o", "UpdateHostKeys=no", "-o", "StrictHostKeyChecking=accept-new")

function Ensure-RsaKey {
    if (-not (Test-Path $RsaKeyPath) -or -not (Test-Path $RsaPubPath)) {
        Log "No RSA key found. Generating: $RsaKeyPath"
        ssh-keygen -t rsa -b 4096 -f $RsaKeyPath -N '""' 2>$null
    }
}

# Remove a stale known_hosts entry when the server's host key has changed.
# Returns $true if a stale entry was removed (callers should retry the probe).
function Repair-StaleHostKey {
    param([string]$Text)
    if ($Text -notmatch 'REMOTE HOST IDENTIFICATION HAS CHANGED' -and $Text -notmatch 'Host key for .* has changed') {
        return $false
    }
    $HostKeyName = if ($Port -eq "22") { $HostAddr } else { "[$HostAddr]:$Port" }
    Log "Host key changed for $HostKeyName; removing stale known_hosts entry"
    & ssh-keygen -R $HostKeyName 2>$null | Out-Null
    return $true
}

# Probe whether the given private key can authenticate non-interactively.
# Returns @{ Ok = <bool>; Text = <verbose ssh output> }
function Test-KeyAuth {
    param([string]$KeyFile)
    $probeArgs = @("-v", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "-o", "IdentitiesOnly=yes", "-i", $KeyFile) + $SshOpts + @("-p", $Port, "${User}@${HostAddr}", "exit 0")
    $text = (& ssh @probeArgs 2>&1 | Out-String)
    if (Repair-StaleHostKey $text) {
        $text = (& ssh @probeArgs 2>&1 | Out-String)
    }
    return @{ Ok = ($LASTEXITCODE -eq 0); Text = $text }
}

# Look for an IdentityFile configured for this target in ~/.ssh/config
$ConfiguredIdentity = ""
if (Test-Path $ConfigPath) {
    $CfgRaw = Get-Content $ConfigPath -Raw
    $TargetAlias22 = "${User}@${HostAddr}"
    $TargetAliasPort = "${User}@${HostAddr}:${Port}"
    foreach ($Blk in ($CfgRaw -split "(?m)(?=^\s*Host\s+)")) {
        if ($Blk -notmatch "^\s*Host\s+") { continue }
        $BlkLines = $Blk -split "`r?`n"
        $BlkAliases = ($BlkLines[0] -replace '^\s*Host\s+', '').Trim() -split '\s+'
        $BlkHostName = ""; $BlkUser = ""; $BlkPort = ""; $BlkIdentity = ""
        foreach ($L in $BlkLines) {
            if ($L -match '^\s+HostName\s+(.+)$') { $BlkHostName = $Matches[1].Trim() }
            elseif ($L -match '^\s+User\s+(.+)$') { $BlkUser = $Matches[1].Trim() }
            elseif ($L -match '^\s+Port\s+(.+)$') { $BlkPort = $Matches[1].Trim() }
            elseif ($L -match '^\s+IdentityFile\s+(.+)$') { $BlkIdentity = $Matches[1].Trim().Trim('"') }
        }
        if ([string]::IsNullOrWhiteSpace($BlkIdentity)) { continue }
        $AliasMatch = ($BlkAliases -contains $TargetAlias22) -or ($BlkAliases -contains $TargetAliasPort)
        $EffPort = $BlkPort
        if ([string]::IsNullOrWhiteSpace($EffPort)) { $EffPort = "22" }
        $PropMatch = ($BlkHostName -eq $HostAddr) -and ($BlkUser -eq $User) -and ($EffPort -eq $Port)
        if ($AliasMatch -or $PropMatch) {
            if ($BlkIdentity -match '^~[\\/]') {
                $BlkIdentity = Join-Path $env:USERPROFILE ($BlkIdentity.Substring(2))
            }
            $ConfiguredIdentity = $BlkIdentity
            break
        }
    }
}

# Key selection: try existing keys first (no install needed if one already works)
$ChosenKey = ""; $ChosenPub = ""; $ChosenKind = ""

if ($ConfiguredIdentity -ne "" -and (Test-Path $ConfiguredIdentity)) {
    if ((Test-KeyAuth $ConfiguredIdentity).Ok) {
        $ChosenKey = $ConfiguredIdentity
        $ChosenPub = "$ConfiguredIdentity.pub"
        $ChosenKind = "custom"
        Log "Using IdentityFile from SSH config: $ConfiguredIdentity"
    }
}

$ProbeEd = $null
if ($ChosenKey -eq "") {
    $ProbeEd = Test-KeyAuth $KeyPath
    if ($ProbeEd.Ok) { $ChosenKey = $KeyPath; $ChosenPub = $PubPath; $ChosenKind = "ed25519"; Log "Existing key works: ed25519" }
}
if ($ChosenKey -eq "" -and (Test-Path $RsaKeyPath)) {
    if ((Test-KeyAuth $RsaKeyPath).Ok) { $ChosenKey = $RsaKeyPath; $ChosenPub = $RsaPubPath; $ChosenKind = "rsa"; Log "Existing key works: rsa" }
}

if ($ChosenKey -eq "") {
    # No usable key on the server yet — install one.
    # Some servers (e.g. old Dropbear < 2017.75) don't support ed25519; prefer RSA for those.
    $PreferRsa = $false
    if ($ProbeEd -and ($ProbeEd.Text -match 'dropbear[^\r\n]*?(\d{4})\.(\d+)')) {
        $DropbearVer = [int]$Matches[1] * 1000 + [int]$Matches[2]
        if ($DropbearVer -lt 2017075) { $PreferRsa = $true }
    }

    $InstallKey = {
        param($PrivPath, $PubFilePath)
        $pubKeyTrim = (Get-Content $PubFilePath -Raw).Trim()
        $remoteCmd = "AUTH_DIR=`$( [ -d /etc/dropbear ] && echo /etc/dropbear || echo ~/.ssh ) && mkdir -p `$AUTH_DIR && chmod 700 `$AUTH_DIR && ( grep -qxF '$pubKeyTrim' `$AUTH_DIR/authorized_keys 2>/dev/null || echo '$pubKeyTrim' >> `$AUTH_DIR/authorized_keys ) && chmod 600 `$AUTH_DIR/authorized_keys"
        # stderr is intentionally not redirected: password / host key prompts and errors stay visible
        ssh @SshOpts -o IdentitiesOnly=yes -i $PrivPath -p $Port "${User}@${HostAddr}" $remoteCmd
    }

    if ($PreferRsa) { $Order = @("rsa", "ed25519") } else { $Order = @("ed25519", "rsa") }
    foreach ($Kind in $Order) {
        if ($Kind -eq "rsa") {
            Ensure-RsaKey
            $CandKey = $RsaKeyPath; $CandPub = $RsaPubPath
        } else {
            $CandKey = $KeyPath; $CandPub = $PubPath
        }
        Log "Installing public key ($Kind) to remote host..."
        & $InstallKey $CandKey $CandPub
        if ((Test-KeyAuth $CandKey).Ok) {
            $ChosenKey = $CandKey; $ChosenPub = $CandPub; $ChosenKind = $Kind
            Log "Key installed and verified: $Kind"
            break
        }
    }
    if ($ChosenKey -eq "") {
        Write-Host "Warning: public key installation could not be verified; you may be asked for a password."
        $ChosenKey = $KeyPath; $ChosenPub = $PubPath; $ChosenKind = "ed25519"
    }
}

# Save to SSH config (skip if resolved from existing alias)
$Date = Get-Date -Format "yyyy-MM-dd"
$HostAlias = if ($Port -eq "22") { "${User}@${HostAddr}" } else { "${User}@${HostAddr}:${Port}" }

$Duplicate = $false
if ($ResolvedFromAlias) {
    $Duplicate = $true
    Log "Using existing SSH config alias for $HostAddr"
} elseif (Test-Path $ConfigPath) {
    # Dedup: check if same HostName + User + Port already exists
    $ConfigRaw = Get-Content $ConfigPath -Raw
    $Blocks = $ConfigRaw -split "(?m)(?=^Host\s)"
    foreach ($Block in $Blocks) {
        if ($Block -match "HostName\s+$([regex]::Escape($HostAddr))") {
            $HasUser = $Block -match "User\s+$([regex]::Escape($User))"
            $HasPort = if ($Port -eq "22") { ($Block -notmatch "Port\s+") -or ($Block -match "Port\s+22\b") } else { $Block -match "Port\s+$Port\b" }
            if ($HasUser -and $HasPort) {
                $Duplicate = $true
                break
            }
        }
    }
}

if ($Duplicate) {
    if (-not $ResolvedFromAlias) {
        Log "SSH config already has entry for $HostAlias"
    }
} else {
    $EntryLines = @("", "# Added by ssk - $Date", "Host $HostAlias", "    HostName $HostAddr", "    User $User", "    Port $Port")
    if ($ChosenKind -eq "rsa") {
        $EntryLines += @("    IdentityFile ~/.ssh/id_rsa", "    IdentitiesOnly yes")
    }
    $EntryLines += @("", "")
    $Entry = $EntryLines -join "`n"
    if (-not (Test-Path $ConfigPath)) {
        Set-Content -Path $ConfigPath -Value $Entry.TrimStart() -NoNewline
    } else {
        Add-Content -Path $ConfigPath -Value $Entry
    }
    Log "Saved to SSH config: Host $HostAlias"
}

ssh @SshOpts -o IdentitiesOnly=yes -i $ChosenKey -p $Port "${User}@${HostAddr}"
