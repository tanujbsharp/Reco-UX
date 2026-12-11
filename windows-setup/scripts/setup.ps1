<#
  Reco setup for a Windows demo laptop. Run it with 1-Setup-Reco.bat.
  It is safe to run again: finished steps are skipped.

  Options (add them after 1-Setup-Reco.bat in a terminal):
    -Bundle <path>       Where Reco-ThinkPad-Private.zip is, if setup can't find it.
    -ReimportDatabases   Replace this laptop's databases with the bundle's copies again.
    -NoHashCheck         Skip download checksum checks (only if a download keeps failing them).
    -NoStart             Don't offer to start Reco at the end.
#>
param(
    [string]$Bundle = '',
    [switch]$ReimportDatabases,
    [switch]$NoHashCheck,
    [switch]$NoStart
)

. (Join-Path $PSScriptRoot 'common.ps1')

$TotalSteps = 10
$script:StepNo = 0
function Write-NextStep([string]$Text) {
    $script:StepNo++
    Write-Step ('[' + $script:StepNo + '/' + $TotalSteps + '] ' + $Text)
}

# ---- 1. This PC -----------------------------------------------------------------

function Step-CheckPc {
    Write-NextStep 'Checking this PC'
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Reco needs 64-bit Windows.' }
    if ([Environment]::OSVersion.Version.Major -lt 10) { throw 'Reco needs Windows 10 or 11.' }
    foreach ($dir in @($BackendDir, $FrontendDir, $LoginDir)) {
        if (-not (Test-Path -LiteralPath $dir)) { throw ('Missing ' + $dir + '. Run setup from the windows-setup folder of the Reco code.') }
    }
    $drive = Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':')) -ErrorAction SilentlyContinue
    if ($drive) {
        $freeGb = [math]::Round($drive.Free / 1GB, 1)
        if ($freeGb -lt 6) { throw ('Only ' + $freeGb + ' GB free on ' + $env:SystemDrive + '. Setup needs about 10 GB.') }
        if ($freeGb -lt 10) { Write-Warn ('Only ' + $freeGb + ' GB free on ' + $env:SystemDrive + '; setup needs about 10 GB.') }
        else { Write-Ok ([string]$freeGb + ' GB free on ' + $env:SystemDrive) }
    }
    Ensure-Dir $ToolsDir
    Ensure-Dir $DownloadDir
    Ensure-Dir $RunDir
    Ensure-Dir $LogDir
    Write-Ok ('Reco code: ' + $RepoRoot)
    Write-Ok ('Tools go in: ' + $ToolsDir)
}

# ---- 2. Private bundle --------------------------------------------------------------

function Test-PrivateFolder([string]$Dir) {
    foreach ($rel in @('.env', 'db\reco_db.sql', 'db\celebrate.sql')) {
        if (-not (Test-Path -LiteralPath (Join-Path $Dir $rel))) { return $false }
    }
    return $true
}

function Find-Bundle {
    if ($Bundle) {
        if (Test-Path -LiteralPath $Bundle) { return (Resolve-Path -LiteralPath $Bundle).Path }
        throw ('There is no file at ' + $Bundle)
    }
    $places = New-Object System.Collections.Generic.List[string]
    foreach ($p in @($RepoRoot, $KitDir, (Join-Path $env:USERPROFILE 'Downloads'), [Environment]::GetFolderPath('Desktop'), $env:USERPROFILE)) {
        if ($p) { $places.Add($p) }
    }
    foreach ($d in [System.IO.DriveInfo]::GetDrives()) {
        try { if ($d.DriveType -eq [System.IO.DriveType]::Removable -and $d.IsReady) { $places.Add($d.RootDirectory.FullName) } } catch { }
    }
    foreach ($p in $places) {
        $candidate = Join-Path $p $BundleName
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Select-BundleFile {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $owner = New-Object System.Windows.Forms.Form
        $owner.TopMost = $true
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = 'Where is ' + $BundleName + '?'
        $dialog.Filter = 'Zip files (*.zip)|*.zip'
        $dialog.InitialDirectory = Join-Path $env:USERPROFILE 'Downloads'
        if ($dialog.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.FileName }
    } catch { }
    return $null
}

function Step-Bundle {
    Write-NextStep 'Private bundle (API keys, database copies, voice model)'
    $zip = Find-Bundle
    if (-not $zip -and -not (Test-PrivateFolder $PrivateDir)) {
        Write-Info ('Could not find ' + $BundleName + '. Pick it in the window that opens.')
        $zip = Select-BundleFile
    }
    if ($zip) {
        Write-Info ('Using ' + $zip)
        if (Test-Path -LiteralPath $PrivateDir) { Remove-Item -LiteralPath $PrivateDir -Recurse -Force }
        Expand-Zip $zip $PrivateDir
        if (-not (Test-PrivateFolder $PrivateDir)) { throw ($zip + ' is not a Reco private bundle (no .env or database copies inside).') }
        Write-Ok 'Unpacked into windows-setup\private (git ignores this folder)'
    } elseif (Test-PrivateFolder $PrivateDir) {
        Write-Ok 'Using the bundle unpacked earlier (windows-setup\private)'
    } else {
        throw ('Copy ' + $BundleName + ' from the Mac into Downloads on this laptop, then run setup again.')
    }
    $source = Join-Path $PrivateDir '.env'
    if (Test-Path -LiteralPath $EnvFile) {
        if ((Get-FileHash -LiteralPath $EnvFile).Hash -ne (Get-FileHash -LiteralPath $source).Hash) {
            Copy-Item -LiteralPath $EnvFile -Destination ($EnvFile + '.before-setup') -Force
            Write-Info 'Saved the previous .env as .env.before-setup'
        }
    }
    Copy-Item -LiteralPath $source -Destination $EnvFile -Force
    Write-Ok '.env with the API keys is in place (same keys as the Mac)'
}

# ---- 3. Visual C++ runtime ------------------------------------------------------------

function Test-VcRuntime {
    $system32 = Join-Path $env:SystemRoot 'System32'
    foreach ($dll in @('vcruntime140.dll', 'vcruntime140_1.dll', 'msvcp140.dll')) {
        if (-not (Test-Path -LiteralPath (Join-Path $system32 $dll))) { return $false }
    }
    return $true
}

# Runs an installer as administrator (Windows asks the user) and waits for it to finish.
function Invoke-Elevated([string]$Exe, [string[]]$ArgList, [string]$What, [string]$ProcessPattern) {
    try {
        $p = Start-Process -FilePath $Exe -ArgumentList $ArgList -Verb RunAs -PassThru
    } catch {
        throw ($What + ' needs administrator permission, and Windows did not get it. Run setup again and click Yes.')
    }
    $p.WaitForExit()
    if ($ProcessPattern) {
        # Some installers hand over to a second process; wait for that one too.
        $deadline = (Get-Date).AddMinutes(30)
        while ((Get-Date) -lt $deadline -and @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like $ProcessPattern }).Count -gt 0) {
            Start-Sleep -Seconds 3
        }
    }
}

function Step-VcRuntime {
    Write-NextStep 'Microsoft Visual C++ runtime (the voice engine needs it)'
    if (Test-VcRuntime) { Write-Ok 'Already installed'; return }
    $exe = Get-Download $VcRedist
    $signature = Get-AuthenticodeSignature -FilePath $exe
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'Microsoft Corporation') {
        throw 'The Visual C++ runtime download is not signed by Microsoft, so setup will not run it.'
    }
    Write-Info 'Installing. Click Yes when Windows asks for permission.'
    Invoke-Elevated $exe @('/install', '/quiet', '/norestart') 'Installing the Visual C++ runtime' 'vc_redist*'
    if (-not (Test-VcRuntime)) {
        throw 'The Visual C++ runtime did not install. Install https://aka.ms/vs/17/release/vc_redist.x64.exe by hand, then run setup again.'
    }
    Write-Ok 'Installed'
}

# ---- 4. XAMPP -----------------------------------------------------------------------

function Step-Xampp {
    Write-NextStep 'XAMPP (the MySQL database server)'
    if (Test-Path -LiteralPath $Mysqld) { Write-Ok ('Already installed in ' + $XamppDir); return }
    if (Test-Path -LiteralPath $XamppDir) {
        throw ($XamppDir + ' exists but has no MySQL in it. Rename that folder, then run setup again.')
    }
    $exe = Get-Download $Xampp
    Write-Info 'Installing into C:\xampp. Click Yes when Windows asks for permission. This takes a few minutes.'
    Invoke-Elevated $exe @('--mode', 'unattended', '--unattendedmodeui', 'minimal', '--launchapps', '0', '--prefix', $XamppDir) 'Installing XAMPP' 'xampp-windows*'
    if (-not ((Test-Path -LiteralPath $Mysqld) -and (Test-Path -LiteralPath $MyIni))) {
        throw ('XAMPP did not finish installing. Run ' + $exe + ' by hand, install it to C:\xampp, then run setup again.')
    }
    Write-Ok ('Installed in ' + $XamppDir)
}

# ---- 5. Databases ---------------------------------------------------------------------

function Import-Database($Db) {
    $name = $Db.Name
    $dump = Join-Path $PrivateDir ('db\' + $name + '.sql')
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $dump).Hash
    $marker = Join-Path $RunDir ('db-' + $name + '.sha256')
    $exists = (Invoke-MysqlQuery ("SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='" + $name + "'")).Output -eq '1'
    $imported = (Test-Path -LiteralPath $marker) -and (([string](Get-Content -LiteralPath $marker -Raw)).Trim() -eq $hash)
    if ($exists -and $imported -and -not $ReimportDatabases) {
        Write-Ok ($name + ' is already imported')
        return
    }
    Write-Info ('Importing ' + $name + ' (a minute or two)...')
    $sql = 'DROP DATABASE IF EXISTS ' + $name + '; CREATE DATABASE ' + $name + ' CHARACTER SET ' + $Db.Charset + ' COLLATE ' + $Db.Collation + ';'
    $r = Invoke-MysqlQuery $sql
    if (-not $r.Ok) { throw ('Could not create the ' + $name + ' database: ' + $r.Output) }
    if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker -Force }
    Import-SqlFile $name $dump
    $expected = @(Select-String -LiteralPath $dump -Pattern '^CREATE TABLE ' -CaseSensitive).Count
    $count = Invoke-MysqlQuery ("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='" + $name + "' AND table_type='BASE TABLE'")
    $actual = 0
    [void][int]::TryParse($count.Output, [ref]$actual)
    if ($actual -lt $expected) { throw ($name + ': only ' + $actual + ' of ' + $expected + ' tables arrived.') }
    [IO.File]::WriteAllText($marker, $hash)
    Write-Ok ($name + ': ' + $actual + ' tables imported')
}

function Step-Databases {
    Write-NextStep 'Databases (start MySQL, import celebrate and reco_db)'
    $changed = $false
    # Only this PC may connect (XAMPP's root user has no password), and allow large rows.
    if (Set-IniValue $MyIni 'mysqld' 'bind-address' '127.0.0.1') { $changed = $true }
    if (Set-IniValue $MyIni 'mysqld' 'max_allowed_packet' '64M') { $changed = $true }
    if ($changed) {
        Write-Ok 'MySQL set to accept connections from this PC only'
        if ((Test-Port $Ports.Mysql) -and (Test-XamppMysql)) { Stop-Mysql }
    }
    Start-Mysql
    Write-Ok 'MySQL is running'
    foreach ($db in $Databases) { Import-Database $db }
}

# ---- 6. Python ----------------------------------------------------------------------

function Find-Python313 {
    foreach ($candidate in @((Join-Path $env:LOCALAPPDATA 'Programs\Python\Python313\python.exe'),
                             (Join-Path $env:ProgramFiles 'Python313\python.exe'))) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Step-Python {
    Write-NextStep 'Python 3.13 and the backend packages (the slowest step: PyTorch is big)'
    $py = Find-Python313
    if ($py) {
        Write-Ok ('Python found: ' + $py)
    } else {
        $exe = Get-Download $Python
        Write-Info 'Installing Python 3.13 for this Windows user...'
        $p = Start-Process -FilePath $exe -PassThru -ArgumentList @('/quiet', 'InstallAllUsers=0', 'PrependPath=0', 'Include_launcher=0',
            'InstallLauncherAllUsers=0', 'Include_test=0', 'Include_doc=0', 'Shortcuts=0', 'AssociateFiles=0')
        $p.WaitForExit()
        $py = Find-Python313
        if (-not $py) { throw ('Python did not install. Run ' + $exe + ' by hand, then run setup again.') }
        Write-Ok ('Python installed: ' + $py)
    }
    if (-not (Test-Path -LiteralPath $VenvPython)) {
        Write-Info 'Creating a private Python environment for Reco...'
        Invoke-Native $py @('-m', 'venv', $VenvDir) 'Creating the Python environment'
    }
    Invoke-Native $VenvPython @('-m', 'pip', 'install', '--upgrade', 'pip') 'Updating pip'
    Invoke-Native $VenvPython @('-m', 'pip', 'install', '-r', (Join-Path $BackendDir 'requirements.txt'),
        '-c', (Join-Path $KitDir 'constraints.txt')) 'Installing the backend packages'
    Invoke-Native $VenvPython @('-c', 'import django, rest_framework, pymysql, anthropic, boto3, whisper, torch; print(''   OK  Backend packages load'')') 'Checking the backend packages'
}

# ---- 7. Voice ----------------------------------------------------------------------

function Step-Voice {
    Write-NextStep 'FFmpeg and the voice model'
    $bin = Get-FfmpegBin
    if ($bin) {
        Write-Ok 'FFmpeg is already here'
    } else {
        $zip = Get-Download $Ffmpeg
        Expand-Zip $zip $ToolsDir
        $bin = Get-FfmpegBin
        if (-not $bin) { throw 'FFmpeg did not unpack.' }
        Write-Ok 'FFmpeg unpacked'
    }
    $env:PATH = $bin + ';' + $env:PATH

    Ensure-Dir $WhisperDir
    $model = Join-Path $WhisperDir 'base.pt'
    if ((Test-Path -LiteralPath $model) -and (Test-Sha256 $model $WhisperSha)) {
        Write-Ok 'Voice model is already here'
    } else {
        $bundled = Join-Path $PrivateDir 'whisper\base.pt'
        if (Test-Path -LiteralPath $bundled) {
            Copy-Item -LiteralPath $bundled -Destination $model -Force
            Write-Ok 'Voice model copied from the bundle'
        } else {
            Write-Info 'Downloading the voice model (145 MB)...'
            Invoke-Native $VenvPython @('-c', 'import whisper; whisper.load_model(''base'')') 'Downloading the voice model'
        }
        if (-not (Test-Sha256 $model $WhisperSha)) { throw ('The voice model file is damaged. Delete ' + $model + ' and run setup again.') }
    }

    Write-Info 'Testing speech-to-text on this PC...'
    $wav = Join-Path $ToolsDir 'voice-test.wav'
    Invoke-Native (Join-Path $bin 'ffmpeg.exe') @('-hide_banner', '-loglevel', 'error', '-y', '-f', 'lavfi',
        '-i', 'anullsrc=r=16000:cl=mono', '-t', '1', $wav) 'Making a test recording'
    Invoke-Native $VenvPython @('-c', 'import sys, whisper; whisper.load_model(''base'').transcribe(sys.argv[1], fp16=False); print(''   OK  Speech-to-text works'')', $wav) 'Testing speech-to-text'
}

# ---- 8. Node.js -------------------------------------------------------------------

function Step-Node {
    Write-NextStep 'Node.js 18 and the web app packages'
    if (Test-Path -LiteralPath $NodeExe) {
        Write-Ok 'Node.js is already here'
    } else {
        $zip = Get-Download $Node
        Expand-Zip $zip $ToolsDir
        if (-not (Test-Path -LiteralPath $NodeExe)) { throw 'Node.js did not unpack.' }
        Write-Ok 'Node.js unpacked'
    }
    $env:PATH = $NodeDir + ';' + $env:PATH
    $apps = @(
        @{ Label = 'Reco app (React)';    Dir = $FrontendDir; Entry = 'node_modules\vite\bin\vite.js' },
        @{ Label = 'login app (Angular)'; Dir = $LoginDir;    Entry = 'node_modules\@angular\cli\bin\ng.js' }
    )
    foreach ($app in $apps) {
        $lock = Join-Path $app.Dir 'package-lock.json'
        $stamp = Join-Path $RunDir ('npm-' + (Split-Path -Leaf $app.Dir) + '.sha256')
        $hash = (Get-FileHash -LiteralPath $lock).Hash
        $installed = (Test-Path -LiteralPath (Join-Path $app.Dir $app.Entry)) -and (Test-Path -LiteralPath $stamp) -and
                     (([string](Get-Content -LiteralPath $stamp -Raw)).Trim() -eq $hash)
        if ($installed) { Write-Ok ('Packages for the ' + $app.Label + ' are already installed'); continue }
        Write-Info ('Installing packages for the ' + $app.Label + '...')
        Push-Location -LiteralPath $app.Dir
        try {
            try {
                Invoke-Native $NpmCmd @('ci', '--no-audit', '--no-fund') 'npm ci'
            } catch {
                Write-Warn 'npm ci failed; trying npm install instead.'
                Invoke-Native $NpmCmd @('install', '--no-audit', '--no-fund') ('Installing packages for the ' + $app.Label)
            }
        } finally {
            Pop-Location
        }
        if (-not (Test-Path -LiteralPath (Join-Path $app.Dir $app.Entry))) { throw ('Packages for the ' + $app.Label + ' did not install.') }
        [IO.File]::WriteAllText($stamp, $hash)
        Write-Ok ('Packages for the ' + $app.Label + ' installed')
    }
}

# ---- 9. Backend check ------------------------------------------------------------

function Step-Backend {
    Write-NextStep 'Checking the backend against the databases'
    Push-Location -LiteralPath $BackendDir
    try {
        Invoke-Native $VenvPython @('manage.py', 'check') 'Backend check'
        Invoke-Native $VenvPython @('manage.py', 'migrate', '--noinput') 'Database migrations'
    } finally {
        Pop-Location
    }
    Write-Ok 'Backend is ready'
}

# ---- 10. Shortcuts --------------------------------------------------------------

function Step-Shortcuts {
    Write-NextStep 'Desktop shortcuts'
    $desktop = [Environment]::GetFolderPath('Desktop')
    $shell = New-Object -ComObject WScript.Shell
    foreach ($s in @(@{ Name = 'Start Reco'; Bat = 'Start-Reco.bat' }, @{ Name = 'Stop Reco'; Bat = 'Stop-Reco.bat' })) {
        $link = $shell.CreateShortcut((Join-Path $desktop ($s.Name + '.lnk')))
        $link.TargetPath = Join-Path $KitDir $s.Bat
        $link.WorkingDirectory = $KitDir
        $link.Description = $s.Name
        $link.Save()
    }
    Write-Ok '"Start Reco" and "Stop Reco" are on the desktop'
}

# ---- Run ----------------------------------------------------------------------------

Ensure-Dir $LogDir
$logFile = Join-Path $LogDir ('setup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
$transcript = $false
try { Start-Transcript -LiteralPath $logFile | Out-Null; $transcript = $true } catch { }

$failed = $false
try {
    Write-Title 'Reco setup'
    Write-Info 'This installs everything Reco needs on this PC. It takes 20 to 40 minutes'
    Write-Info 'and downloads about 1.5 GB. Windows asks for permission once or twice: click Yes.'
    Step-CheckPc
    Step-Bundle
    Step-VcRuntime
    Step-Xampp
    Step-Databases
    Step-Python
    Step-Voice
    Step-Node
    Step-Backend
    Step-Shortcuts
    Write-Title 'Setup finished'
    Write-Info 'Start Reco with the "Start Reco" shortcut on the desktop, and stop it with "Stop Reco".'
} catch {
    $failed = $true
    Write-Host ''
    Write-Host ('SETUP STOPPED: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ''
    Write-Host ('Full log: ' + $logFile)
    Write-Host 'Fix the problem above, then run 1-Setup-Reco.bat again. Finished steps are skipped.'
} finally {
    if ($transcript) { try { Stop-Transcript | Out-Null } catch { } }
}

if ($failed) { exit 1 }
if (-not $NoStart) {
    Write-Host ''
    $answer = Read-Host 'Start Reco now? [Y/n]'
    if ($answer -notmatch '^\s*[nN]') {
        & (Join-Path $PSScriptRoot 'start.ps1')
        exit $LASTEXITCODE
    }
}
exit 0
