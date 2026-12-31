<#
Builds the GlOS test bench from nothing:  .\build.ps1
Rebuilds only our packages:               .\build.ps1 -PackagesOnly
Takes Arch as it was on one day:          .\build.ps1 -Day 2026/12/29
Uses little memory, no window and no 3D:  .\build.ps1 -Small

Everything it makes goes in one folder on drive D. It only works on a virtual
disk, which is a file in that folder. No real disk is ever passed on.
#>
param([switch]$PackagesOnly, [switch]$Small, [ValidatePattern('^(\d{4}/\d\d/\d\d)?$')][string]$Day = '', [string]$Folder = 'D:\GlOS-VM')
$ErrorActionPreference = 'Stop'

$vmware = 'HKLM:\SOFTWARE\VMware, Inc.\VMware Workstation', 'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Workstation' |
    Where-Object { Test-Path $_ } | ForEach-Object { (Get-ItemProperty $_).InstallPath } | Select-Object -First 1
if (-not $vmware) { throw 'VMware Workstation is not installed.' }
$vmrun  = Join-Path $vmware 'vmrun.exe'
$vmx    = Join-Path $Folder 'GlOS.vmx'
$disk   = Join-Path $Folder 'GlOS.vmdk'
$seed   = Join-Path $Folder 'seed.iso'
$key    = Join-Path $Folder 'key'
$iso    = Join-Path $Folder 'archlinux-2026.12.01-x86_64.iso'
$isoSum = 'f8afaefe7db7f33017f6b510526f565867b4482977c68e8b2d3b6471f274f468'

function Invoke-Native([string]$what, [scriptblock]$command) {
    # Windows PowerShell treats any warning text from a program as a failure,
    # so go by the exit code alone.
    $ErrorActionPreference = 'Continue'
    & $command
    if ($LASTEXITCODE -ne 0) { throw "$what failed (code $LASTEXITCODE)" }
}
function Get-SshOptions([string]$system) {
    # Two lists, because the install image and the finished system have different identities.
    '-i', $key, '-o', 'IdentitiesOnly=yes', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=5',
    '-o', 'StrictHostKeyChecking=accept-new', '-o', "UserKnownHostsFile=$Folder\known-$system", '-o', 'LogLevel=ERROR'
}
function Start-Machine {
    # Started on its own: the VMware window would otherwise hold on to this
    # script's output, and the script would wait until the window is closed.
    $p = Start-Process $vmrun -ArgumentList '-T', 'ws', 'start', "`"$vmx`"", $(if ($Small) { 'nogui' } else { 'gui' }) -WindowStyle Hidden -PassThru
    $null = $p.Handle
    if (-not $p.WaitForExit(90000)) { throw 'VMware did not start the virtual machine. Look for a question in its window.' }
    if ($p.ExitCode -ne 0) { throw "Starting the virtual machine failed (code $($p.ExitCode))" }
    # VMware turns 3D off without a word when Windows is short of memory.
    if (-not $Small -and (Select-String (Join-Path $Folder 'vmware.log') -Pattern 'msg\.mks\.no3D' -Quiet)) {
        throw 'VMware started the machine without 3D. Close some programs to free memory, shut the machine down and try again.'
    }
}
function Test-Running { @(& $vmrun list) -contains $vmx }
function Find-Lease {
    # The last address that VMware's network gave to this machine.
    $mac = Select-String $vmx -Pattern '^ethernet0\.generatedAddress = "(.+)"' | ForEach-Object { $_.Matches[0].Groups[1].Value } | Select-Object -First 1
    $file = "$env:ProgramData\VMware\vmnetdhcp.leases"
    if (-not $mac -or -not (Test-Path $file)) { return }
    [regex]::Matches((Get-Content $file -Raw), '(?s)lease ([\d.]+) \{(.*?)\n\}') | Where-Object { $_.Groups[2].Value -match [regex]::Escape($mac) } |
        ForEach-Object { $_.Groups[1].Value } | Select-Object -Last 1
}
function Wait-Guest([string]$user, [string]$system, [int]$seconds = 240) {
    $ErrorActionPreference = 'Continue'
    $until = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $until) {
        $ip = & $vmrun getGuestIPAddress $vmx 2>$null
        if ("$ip" -notmatch '^\d+(\.\d+){3}$') { $ip = Find-Lease } # now and then VMware does not know it
        if ("$ip" -match '^\d+(\.\d+){3}$') {
            $o = Get-SshOptions $system
            $answer = & ssh $o "$user@$ip" 'echo ready' 2>$null
            if ($answer -eq 'ready') { return "$ip" }
        }
        Start-Sleep 3
    }
    throw "The virtual machine did not answer within $seconds seconds."
}
function Write-Text([string]$path, [string]$text) {
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
}
function Set-CdDrives([string]$state) {
    $lines = Get-Content $vmx | Where-Object { $_ -notmatch '^sata0:[01]\.startConnected' }
    $lines += "sata0:0.startConnected = `"$state`"", "sata0:1.startConnected = `"$state`""
    Write-Text $vmx (($lines -join "`n") + "`n")
}

if (-not $PackagesOnly) {
    if (Test-Path $disk) { throw "There is already a test bench in $Folder. Move or delete that folder to start again." }
    if (-not (Test-Path $iso)) { throw "The Arch image is missing: $iso" }
    Write-Host '== Checking the Arch image'
    if ((Get-FileHash $iso -Algorithm SHA256).Hash -ne $isoSum) { throw 'The Arch image does not match its official checksum.' }

    Write-Host '== Creating the virtual machine'
    # A new machine has a new identity.
    Remove-Item "$Folder\known-install", "$Folder\known-system" -ErrorAction SilentlyContinue
    if (-not (Test-Path $key)) {
        Invoke-Native 'Making the key' { ssh-keygen -q -t ed25519 -N '""' -C glos-testbench -f $key }
        Invoke-Native 'Protecting the key' { icacls $key /inheritance:r /grant:r "$($env:USERNAME):F" | Out-Null }
    }
    $seedDir = Join-Path $Folder 'seed'
    New-Item -ItemType Directory -Force $seedDir | Out-Null
    Write-Text "$seedDir\meta-data" "instance-id: glos-testbench`nlocal-hostname: glos-install`n"
    Write-Text "$seedDir\user-data" @"
#cloud-config
disable_root: false
ssh_pwauth: false
write_files:
  - path: /root/.ssh/authorized_keys
    permissions: '0600'
    content: |
      $((Get-Content "$key.pub" -Raw).Trim())
"@
    Invoke-Native 'Making the settings disc' { & "$vmware\mkisofs.exe" -quiet -V CIDATA -J -r -o $seed $seedDir }
    Invoke-Native 'Making the virtual disk' { & "$vmware\vmware-vdiskmanager.exe" -c -s 80GB -a nvme -t 1 $disk | Out-Null }

    Write-Text $vmx @"
.encoding = "UTF-8"
config.version = "8"
virtualHW.version = "22"
displayName = "GlOS test bench"
guestOS = "other6xlinux-64"
firmware = "efi"
uefi.secureBoot.enabled = "FALSE"
numvcpus = "$(if ($Small) { 4 } else { 8 })"
cpuid.coresPerSocket = "$(if ($Small) { 4 } else { 8 })"
memsize = "$(if ($Small) { 2560 } else { 8192 })"
pciBridge0.present = "TRUE"
pciBridge4.present = "TRUE"
pciBridge4.virtualDev = "pcieRootPort"
pciBridge4.functions = "8"
pciBridge5.present = "TRUE"
pciBridge5.virtualDev = "pcieRootPort"
pciBridge5.functions = "8"
vmci0.present = "TRUE"
hpet0.present = "TRUE"
floppy0.present = "FALSE"
usb.present = "TRUE"
ehci.present = "TRUE"
usb_xhci.present = "TRUE"
nvme0.present = "TRUE"
nvme0:0.present = "TRUE"
nvme0:0.fileName = "GlOS.vmdk"
sata0.present = "TRUE"
sata0:0.present = "TRUE"
sata0:0.deviceType = "cdrom-image"
sata0:0.fileName = "$(Split-Path $iso -Leaf)"
sata0:1.present = "TRUE"
sata0:1.deviceType = "cdrom-image"
sata0:1.fileName = "seed.iso"
ethernet0.present = "TRUE"
ethernet0.connectionType = "nat"
ethernet0.virtualDev = "vmxnet3"
ethernet0.addressType = "generated"
mks.enable3d = "$(if ($Small) { 'FALSE' } else { 'TRUE' })"
svga.graphicsMemoryKB = "2097152"
svga.autodetect = "TRUE"
sound.present = "TRUE"
sound.virtualDev = "hdaudio"
sound.autodetect = "TRUE"
sound.fileName = "-1"
tools.syncTime = "TRUE"
msg.autoAnswer = "TRUE"
hint.loader.mitigations.wsAndFusion = "FALSE"
"@
    Set-CdDrives 'TRUE'

    Write-Host '== Starting the Arch image'
    Start-Machine
    $ip = Wait-Guest root install
    $o = Get-SshOptions install
    Invoke-Native 'Copying the installer' { scp $o "$PSScriptRoot\vm\install.sh" "root@${ip}:/root/install.sh" }
    Invoke-Native 'Installing Arch' { ssh $o "root@$ip" "sed -i 's/\r//' install.sh && DAY=$Day bash install.sh" }

    Write-Host '== Restarting into the new system'
    Invoke-Native 'Stopping the virtual machine' { & $vmrun -T ws stop $vmx soft }
    Set-CdDrives 'FALSE'
}

if (-not (Test-Running)) { Start-Machine }
$ip = Wait-Guest glos system
$o = Get-SshOptions system
Write-Host '== Building our packages (Hyprland takes the longest)'
Invoke-Native 'Clearing the old copy' { ssh $o "glos@$ip" 'rm -rf ~/packages' }
Invoke-Native 'Copying the packages' { scp -r $o "$PSScriptRoot\packages" "glos@${ip}:packages" }
Invoke-Native 'Building the packages' { ssh $o "glos@$ip" "{ grep -rlIZ `$'\r' packages || true; } | xargs -0r sed -i 's/\r`$//' && bash packages/build.sh" }
# greetd signs in by itself only once per start-up, unless its marker is gone.
Invoke-Native 'Starting the desktop' { ssh $o "glos@$ip" 'sudo systemctl stop greetd; sudo rm -f /run/greetd.run; sudo systemctl start greetd' }
Write-Host "== Ready. The test bench is at $ip"
