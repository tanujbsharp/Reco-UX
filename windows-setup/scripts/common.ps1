# Shared settings and helpers for the Reco Windows kit (dot-sourced by setup, start and stop).
# Keep this file ASCII-only: Windows PowerShell 5.1 reads files without a BOM as ANSI.

Set-StrictMode -Version 1.0
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest is very slow when it draws a progress bar
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }

if (-not (Test-Path variable:NoHashCheck)) { $NoHashCheck = $false }
if (-not (Test-Path variable:ReimportDatabases)) { $ReimportDatabases = $false }

# Python reads and writes UTF-8 by default here, as it does on the Mac.
$env:PYTHONUTF8 = '1'
$env:PIP_DISABLE_PIP_VERSION_CHECK = '1'
$env:NG_CLI_ANALYTICS = 'false'

# ---- Locations ----------------------------------------------------------------

$KitDir      = Split-Path -Parent $PSScriptRoot
$RepoRoot    = Split-Path -Parent $KitDir
$BackendDir  = Join-Path $RepoRoot 'reco-backend'
$FrontendDir = Join-Path $RepoRoot 'Reco-Frontend'
$LoginDir    = Join-Path $RepoRoot 'reco-login'
$PrivateDir  = Join-Path $KitDir 'private'
$EnvFile     = Join-Path $RepoRoot '.env'

$ToolsDir    = Join-Path $env:LOCALAPPDATA 'RecoKit'
$DownloadDir = Join-Path $ToolsDir 'downloads'
$RunDir      = Join-Path $ToolsDir 'run'
$LogDir      = Join-Path $ToolsDir 'logs'
$VenvDir     = Join-Path $ToolsDir 'venv'
$VenvPython  = Join-Path $VenvDir 'Scripts\python.exe'

$XamppDir    = 'C:\xampp'
$MysqlBin    = Join-Path $XamppDir 'mysql\bin'
$Mysqld      = Join-Path $MysqlBin 'mysqld.exe'
$MysqlExe    = Join-Path $MysqlBin 'mysql.exe'
$MysqlAdmin  = Join-Path $MysqlBin 'mysqladmin.exe'
$MyIni       = Join-Path $MysqlBin 'my.ini'

$BundleName  = 'Reco-ThinkPad-Private.zip'
$WhisperDir  = Join-Path $env:USERPROFILE '.cache\whisper'
$WhisperSha  = 'ED3A0B6B1C0EDF879AD9B11B1AF5A0E6AB5DB9205F891F668F8B0E6C6326E34E'

# ---- Pinned downloads (official sources, SHA-256 checked) ------------------------

$Python = @{
    Name   = 'Python 3.13.17'
    File   = 'python-3.13.17-amd64.exe'
    Url    = 'https://www.python.org/ftp/python/3.13.17/python-3.13.17-amd64.exe'
    Sha256 = '5DA012101BA2E17113A9A1CD901E9CE1441086F2B7ECB5DE06EC94163899A190'
}
$Node = @{
    Name   = 'Node.js 18.20.8'
    File   = 'node-v18.20.8-win-x64.zip'
    Folder = 'node-v18.20.8-win-x64'
    Url    = 'https://nodejs.org/dist/v18.20.8/node-v18.20.8-win-x64.zip'
    Sha256 = '1A1E40260A6FACBA83636E4CD0BA01EB5BD1386896824B36645AFBA44857384A'
}
$Ffmpeg = @{
    Name   = 'FFmpeg 9.1'
    File   = 'ffmpeg-9.1-essentials_build.zip'
    Url    = 'https://github.com/GyanD/codexffmpeg/releases/download/9.1/ffmpeg-9.1-essentials_build.zip'
    Sha256 = 'B9BBBB3ACECE000CBEEC994F856649354E52C773807841E78908374B24D658FD'
}
$Xampp = @{
    Name   = 'XAMPP 8.2.12'
    File   = 'xampp-windows-x64-8.2.12-0-VS16-installer.exe'
    Url    = 'https://sourceforge.net/projects/xampp/files/XAMPP%20Windows/8.2.12/xampp-windows-x64-8.2.12-0-VS16-installer.exe/download'
    Sha256 = '12E818CE5AEC79FE646606DF3A80B35DA865EC0213646AD7C92044DCFCEC7535'
}
# Microsoft only publishes "latest" for this one, so its signature is checked instead of a hash.
$VcRedist = @{
    Name   = 'Microsoft Visual C++ runtime'
    File   = 'vc_redist.x64.exe'
    Url    = 'https://aka.ms/vs/17/release/vc_redist.x64.exe'
    Sha256 = ''
}

$NodeDir = Join-Path $ToolsDir $Node.Folder
$NodeExe = Join-Path $NodeDir 'node.exe'
$NpmCmd  = Join-Path $NodeDir 'npm.cmd'

# celebrate goes first: three reco_db views read from it, and a view can't be created before its tables.
$Databases = @(
    @{ Name = 'celebrate'; Charset = 'utf8mb4'; Collation = 'utf8mb4_general_ci' },
    @{ Name = 'reco_db';   Charset = 'utf8mb4'; Collation = 'utf8mb4_unicode_ci' }
)

$Ports = @{ Mysql = 3306; Backend = 8000; Login = 4200; App = 5173 }
$LoginUrl = 'http://localhost:4200/'   # must be "localhost": the login app picks its API address from the host name

# ---- Output -------------------------------------------------------------------

function Write-Title([string]$Text) {
    Write-Host ''
    Write-Host ('=' * 66) -ForegroundColor DarkCyan
    Write-Host ('  ' + $Text) -ForegroundColor Cyan
    Write-Host ('=' * 66) -ForegroundColor DarkCyan
}
function Write-Step([string]$Text) { Write-Host ''; Write-Host ('>> ' + $Text) -ForegroundColor Cyan }
function Write-Ok([string]$Text)   { Write-Host ('   OK  ' + $Text) -ForegroundColor Green }
function Write-Info([string]$Text) { Write-Host ('       ' + $Text) }
function Write-Warn([string]$Text) { Write-Host ('   !!  ' + $Text) -ForegroundColor Yellow }

# ---- General helpers ----------------------------------------------------------

function Ensure-Dir([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -ItemType Directory -Force -Path $Path | Out-Null }
}

# Runs a program, shows its output, and stops setup if it fails.
function Invoke-Native([string]$Exe, [object[]]$Arguments, [string]$What) {
    $ErrorActionPreference = 'Continue'   # Windows PowerShell treats a program's warnings as errors otherwise
    & $Exe @Arguments
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        if (-not $What) { $What = [IO.Path]::GetFileName($Exe) }
        throw ($What + ' failed (exit code ' + $code + ').')
    }
}

function Test-Sha256([string]$Path, [string]$Expected) {
    if (-not $Expected) { return $true }
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
    return ($actual -eq $Expected.ToUpperInvariant())
}

# Downloads a pinned file into the kit's download folder (kept for re-runs) and checks it.
function Get-Download($Spec) {
    Ensure-Dir $DownloadDir
    $dest = Join-Path $DownloadDir $Spec.File
    if ($Spec.Sha256 -and (Test-Path -LiteralPath $dest) -and (Test-Sha256 $dest $Spec.Sha256)) {
        Write-Ok ($Spec.Name + ' already downloaded')
        return $dest
    }
    $part = $dest + '.part'
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    for ($try = 1; $try -le 3; $try++) {
        Write-Info ('Downloading ' + $Spec.Name + ' (try ' + $try + ' of 3)...')
        if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force }
        $ok = $false
        if (Test-Path -LiteralPath $curl) {
            try {
                Invoke-Native $curl @('-fL', '--retry', '3', '--retry-delay', '5', '--connect-timeout', '30', '-o', $part, $Spec.Url) 'Download'
                $ok = $true
            } catch { Write-Warn $_.Exception.Message }
        } else {
            try { Invoke-WebRequest -Uri $Spec.Url -OutFile $part -UseBasicParsing; $ok = $true } catch { Write-Warn $_.Exception.Message }
        }
        if ($ok -and (Test-Path -LiteralPath $part)) {
            if ($NoHashCheck -or (Test-Sha256 $part $Spec.Sha256)) {
                Move-Item -LiteralPath $part -Destination $dest -Force
                Write-Ok ($Spec.Name + ' downloaded')
                return $dest
            }
            Write-Warn 'The download does not match its published checksum. Trying again.'
        }
        Start-Sleep -Seconds 3
    }
    throw ('Could not download ' + $Spec.Name + '. Check the internet connection and run setup again. ' +
           'Or download ' + $Spec.Url + ' by hand, save it as ' + $dest + ', and run setup again.')
}

function Expand-Zip([string]$Zip, [string]$Destination) {
    Ensure-Dir $Destination
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (Test-Path -LiteralPath $tar) {
        Invoke-Native $tar @('-xf', $Zip, '-C', $Destination) ('Unpacking ' + [IO.Path]::GetFileName($Zip))
    } else {
        Expand-Archive -LiteralPath $Zip -DestinationPath $Destination -Force
    }
}

function Get-FfmpegBin {
    foreach ($dir in @(Get-ChildItem -LiteralPath $ToolsDir -Directory -Filter 'ffmpeg-*' -ErrorAction SilentlyContinue)) {
        $exe = Get-ChildItem -LiteralPath $dir.FullName -Recurse -Filter 'ffmpeg.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($exe) { return $exe.DirectoryName }
    }
    return $null
}

function Get-LogTail([string]$Path, [int]$Lines) {
    if (Test-Path -LiteralPath $Path) { return ((Get-Content -LiteralPath $Path -Tail $Lines) -join [Environment]::NewLine) }
    return '(no log)'
}

# Rewrites key=value inside one [section] of an ini file. Returns $true if the file changed.
function Set-IniValue([string]$Path, [string]$Section, [string]$Key, [string]$Value) {
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($l in [IO.File]::ReadAllLines($Path)) { $lines.Add($l) }
    $start = -1
    $end = $lines.Count
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($start -lt 0) {
            if ($t -ieq ('[' + $Section + ']')) { $start = $i }
        } elseif ($t.StartsWith('[')) {
            $end = $i
            break
        }
    }
    if ($start -lt 0) { throw ('No [' + $Section + '] section in ' + $Path) }
    $pattern = '^\s*' + ($Key -replace '[-_]', '[-_]') + '\s*='
    $wanted = $Key + '=' + $Value
    $found = $false
    $changed = $false
    for ($i = $start + 1; $i -lt $end; $i++) {
        if ($lines[$i] -match $pattern) {
            $found = $true
            if ($lines[$i].Trim() -ne $wanted) { $lines[$i] = $wanted; $changed = $true }
        }
    }
    if (-not $found) { $lines.Insert($start + 1, $wanted); $changed = $true }
    if ($changed) {
        $backup = $Path + '.before-reco'
        if (-not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $Path -Destination $backup }
        [IO.File]::WriteAllLines($Path, [string[]]$lines.ToArray())   # UTF-8 without a BOM, which MySQL needs
    }
    return $changed
}

# ---- Ports and processes ------------------------------------------------------

function Test-Port([int]$Port) {
    foreach ($addr in @('127.0.0.1', '::1')) {
        $family = [System.Net.Sockets.AddressFamily]::InterNetwork
        if ($addr -eq '::1') { $family = [System.Net.Sockets.AddressFamily]::InterNetworkV6 }
        $client = $null
        try {
            $client = New-Object System.Net.Sockets.TcpClient($family)
            $pending = $client.BeginConnect($addr, $Port, $null, $null)
            if ($pending.AsyncWaitHandle.WaitOne(400) -and $client.Connected) { return $true }
        } catch {
        } finally {
            if ($client) { $client.Close() }
        }
    }
    return $false
}

function Get-PortProcesses([int]$Port) {
    $result = @()
    $connections = @()
    try { $connections = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop) } catch { $connections = @() }
    foreach ($c in $connections) {
        $p = Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue
        if ($p -and -not ($result | Where-Object { $_.Id -eq $p.Id })) { $result += $p }
    }
    return $result
}

function Stop-Tree([int]$ProcessId) {
    $ErrorActionPreference = 'Continue'
    $null = & taskkill.exe /PID $ProcessId /T /F 2>&1
}

# Starts a program with no window; its output goes to the logs folder.
function Start-Hidden([string]$Name, [string]$Exe, [object[]]$ArgList, [string]$WorkDir) {
    Ensure-Dir $LogDir
    Ensure-Dir $RunDir
    $out = Join-Path $LogDir ($Name + '.log')
    $err = Join-Path $LogDir ($Name + '.errors.log')
    $noInput = Join-Path $RunDir 'no-input.txt'
    if (-not (Test-Path -LiteralPath $noInput)) { [IO.File]::WriteAllText($noInput, '') }
    $p = Start-Process -FilePath $Exe -ArgumentList $ArgList -WorkingDirectory $WorkDir -WindowStyle Hidden `
        -RedirectStandardInput $noInput -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
    [IO.File]::WriteAllText((Join-Path $RunDir ($Name + '.pid')), [string]$p.Id)
    return $p
}

function Test-HttpUp([string]$Url) {
    try {
        $null = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 15
        return $true
    } catch [System.Net.WebException] {
        return ($null -ne $_.Exception.Response)   # any HTTP answer means the server is up
    } catch {
        return $false
    }
}

function Wait-Up([string]$Name, [string]$Label, [string]$Url, [int]$Seconds, $Process) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if ($Process -and $Process.HasExited) {
            throw ('The ' + $Label + ' stopped while starting. End of its log:' + [Environment]::NewLine +
                   (Get-LogTail (Join-Path $LogDir ($Name + '.errors.log')) 25))
        }
        if (Test-HttpUp $Url) { return }
        Start-Sleep -Milliseconds 800
    }
    throw ('The ' + $Label + ' did not start within ' + $Seconds + ' seconds. Its logs are in ' + $LogDir)
}

# The django-q worker has no web page to check, so wait for its log to say the cluster is running.
# Returns $false if it stopped or didn't get there in time.
function Wait-Worker([int]$Seconds, $Process) {
    $log = Join-Path $LogDir 'worker.errors.log'   # Python logs to stderr
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if ($Process.HasExited) { return $false }
        try {
            if ((Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -Pattern 'Q Cluster .+ running' -Quiet)) { return $true }
        } catch { }
        Start-Sleep -Milliseconds 800
    }
    return $false
}

# Stops the backend, django-q worker, login app and Reco app, including copies left from an earlier run.
function Stop-RecoApps([switch]$Strict) {
    foreach ($name in @('backend', 'worker', 'login', 'app')) {
        $pidFile = Join-Path $RunDir ($name + '.pid')
        if (-not (Test-Path -LiteralPath $pidFile)) { continue }
        $procId = 0
        [void][int]::TryParse(([string](Get-Content -LiteralPath $pidFile -Raw)).Trim(), [ref]$procId)
        if ($procId -gt 0) {
            $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
            if ($p -and ($p.ProcessName -in @('python', 'node'))) { Stop-Tree $procId }
        }
        Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
    }
    # The worker has no port to find it by, so also stop one started some other way (by hand, say).
    try {
        foreach ($p in @(Get-CimInstance -ClassName Win32_Process -Filter "Name = 'python.exe'" -ErrorAction Stop)) {
            $cmd = [string]$p.CommandLine
            if ($cmd.IndexOf($VenvPython, [StringComparison]::OrdinalIgnoreCase) -ge 0 -and $cmd -match '\bqcluster\b') {
                Stop-Tree ([int]$p.ProcessId)
            }
        }
    } catch { }
    foreach ($port in @($Ports.Backend, $Ports.Login, $Ports.App)) {
        foreach ($p in @(Get-PortProcesses $port)) {
            if ($p.ProcessName -in @('python', 'node')) {
                Stop-Tree $p.Id
            } elseif ($Strict) {
                throw ('Port ' + $port + ' is used by another program (' + $p.ProcessName + '). Close it and try again.')
            } else {
                Write-Warn ('Port ' + $port + ' is used by ' + $p.ProcessName + '; left it running.')
            }
        }
    }
    foreach ($port in @($Ports.Backend, $Ports.Login, $Ports.App)) {
        for ($i = 0; $i -lt 20 -and (Test-Port $port); $i++) { Start-Sleep -Milliseconds 500 }
    }
}

# ---- MySQL (XAMPP) ------------------------------------------------------------

function Invoke-MysqlQuery([string]$Sql) {
    $ErrorActionPreference = 'Continue'
    $output = & $MysqlExe '--user=root' '--host=127.0.0.1' '--port=3306' '--protocol=TCP' '--batch' '--skip-column-names' '-e' $Sql 2>&1
    $code = $LASTEXITCODE
    $text = (@($output) | ForEach-Object { [string]$_ }) -join "`n"
    return New-Object PSObject -Property @{ Ok = ($code -eq 0); Output = $text.Trim() }
}

# True when the server on port 3306 is this PC's XAMPP MySQL (root, no password).
function Test-XamppMysql {
    $r = Invoke-MysqlQuery 'SELECT @@basedir'
    return ($r.Ok -and ($r.Output -match 'xampp'))
}

function Start-Mysql {
    if (Test-Port $Ports.Mysql) {
        if (Test-XamppMysql) { return }
        throw ('Another database server is already using port 3306. Stop it (for example the MySQL service in services.msc) and try again.')
    }
    Start-Process -FilePath $Mysqld -ArgumentList @(('--defaults-file=' + $MyIni), '--standalone') -WorkingDirectory $XamppDir -WindowStyle Hidden
    $deadline = (Get-Date).AddSeconds(90)
    while ((Get-Date) -lt $deadline) {
        if ((Test-Port $Ports.Mysql) -and (Invoke-MysqlQuery 'SELECT 1').Ok) { return }
        Start-Sleep -Milliseconds 800
    }
    throw ('MySQL did not start. End of its log:' + [Environment]::NewLine +
           (Get-LogTail (Join-Path $XamppDir 'mysql\data\mysql_error.log') 15))
}

function Stop-Mysql {
    if (-not (Test-Port $Ports.Mysql)) { return }
    if (-not (Test-XamppMysql)) { return }
    Invoke-Native $MysqlAdmin @('--user=root', '--host=127.0.0.1', '--port=3306', '--protocol=TCP', 'shutdown') 'Stopping MySQL'
    for ($i = 0; $i -lt 60 -and (Test-Port $Ports.Mysql); $i++) { Start-Sleep -Milliseconds 500 }
}

# Streams a .sql file into mysql's input, byte for byte (PowerShell has no "<" redirection).
function Import-SqlFile([string]$Database, [string]$File) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $MysqlExe
    $psi.Arguments = '--user=root --host=127.0.0.1 --port=3306 --protocol=TCP --default-character-set=utf8mb4 --max-allowed-packet=256M --database=' + $Database
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEndAsync()
    $stderr = $proc.StandardError.ReadToEndAsync()
    $source = [System.IO.File]::OpenRead($File)
    try {
        try { $source.CopyTo($proc.StandardInput.BaseStream, 1048576) } catch { }   # mysql stops reading after an error; stderr says why
        try { $proc.StandardInput.Close() } catch { }
    } finally {
        $source.Dispose()
    }
    $proc.WaitForExit()
    $null = $stdout.Result
    if ($proc.ExitCode -ne 0) { throw ('Importing ' + $Database + ' failed: ' + $stderr.Result.Trim()) }
}
