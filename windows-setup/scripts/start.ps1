<#
  Starts Reco on this laptop: MySQL, the Django backend, the django-q worker (background
  tasks), the login app and the Reco app, then opens the login page. Run it with Start-Reco.bat (or the "Start Reco" desktop shortcut).
  Option: -NoBrowser   Don't open the browser.
#>
param([switch]$NoBrowser)

. (Join-Path $PSScriptRoot 'common.ps1')

function Assert-SetUp {
    $missing = @()
    foreach ($f in @($EnvFile, $VenvPython, $NodeExe, $Mysqld,
                     (Join-Path $FrontendDir 'node_modules\vite\bin\vite.js'),
                     (Join-Path $LoginDir 'node_modules\@angular\cli\bin\ng.js'))) {
        if (-not (Test-Path -LiteralPath $f)) { $missing += $f }
    }
    if (-not (Get-FfmpegBin)) { $missing += 'FFmpeg' }
    if ($missing.Count -gt 0) {
        throw ('Reco is not set up on this PC yet. Run windows-setup\1-Setup-Reco.bat first. Missing: ' + ($missing -join ', '))
    }
}

# Node serves "localhost" on whichever address Windows lists first (usually ::1), and
# browsers try that one first. Serve the backend on the same one: Windows takes about
# 2 seconds to refuse a connection before a browser falls back to the other address.
function Get-LocalhostAddress {
    try {
        $first = [System.Net.Dns]::GetHostAddresses('localhost') | Select-Object -First 1
        if ($first -and $first.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) { return '[::1]' }
    } catch { }
    return '127.0.0.1'
}

try {
    Write-Title 'Starting Reco'
    Assert-SetUp

    Write-Step 'Clearing anything left from an earlier run'
    Stop-RecoApps -Strict
    Write-Ok 'Done'

    Write-Step 'Database (MySQL)'
    Start-Mysql
    Write-Ok 'MySQL is running'

    $env:PATH = $NodeDir + ';' + (Get-FfmpegBin) + ';' + $env:PATH
    # OpenSearch isn't installed here (or on the Mac). Reco tries it on most requests and
    # carries on without it. The Mac refuses that connection at once, but Windows takes
    # about 2 seconds per try, so point it at 0.0.0.0, which Windows rejects immediately.
    # This only affects processes started by this script; .env is unchanged.
    $env:OPENSEARCH_HOST = '0.0.0.0'

    Write-Step 'Backend (Django)'
    $address = (Get-LocalhostAddress) + ':' + $Ports.Backend
    $backend = Start-Hidden 'backend' $VenvPython @('manage.py', 'runserver', $address, '--noreload') $BackendDir
    Write-Ok ('Starting on ' + $address)

    Write-Step 'Background worker (django-q)'
    $worker = Start-Hidden 'worker' $VenvPython @('manage.py', 'qcluster') $BackendDir
    Write-Ok 'Starting'

    Write-Step 'Login app (Angular)'
    $login = Start-Hidden 'login' $NodeExe @('node_modules\@angular\cli\bin\ng.js', 'serve', '--port', $Ports.Login) $LoginDir
    Write-Ok ('Starting on port ' + $Ports.Login)

    Write-Step 'Reco app (React)'
    $app = Start-Hidden 'app' $NodeExe @('node_modules\vite\bin\vite.js', '--port', $Ports.App, '--strictPort') $FrontendDir
    Write-Ok ('Starting on port ' + $Ports.App)

    Write-Step 'Waiting for everything to answer (the first start can take a couple of minutes)'
    Wait-Up 'backend' 'backend' ('http://localhost:' + $Ports.Backend + '/admin/login/') 180 $backend
    Write-Ok 'Backend is up'
    Wait-Up 'app' 'Reco app' ('http://localhost:' + $Ports.App + '/') 180 $app
    Write-Ok 'Reco app is up'
    Wait-Up 'login' 'login app' ('http://localhost:' + $Ports.Login + '/') 300 $login
    Write-Ok 'Login app is up'
    # Reco works without the worker (only background tasks need it), so this warns instead of stopping.
    if (Wait-Worker 60 $worker) {
        Write-Ok 'Background worker is up'
    } else {
        Write-Warn ('The background worker did not start, so background tasks will not run. Its log: ' +
                    (Join-Path $LogDir 'worker.errors.log'))
    }

    if (-not $NoBrowser) { Start-Process $LoginUrl }

    Write-Title 'Reco is running'
    Write-Info ('Login page: ' + $LoginUrl)
    Write-Info 'To stop it, double-click "Stop Reco" on the desktop.'
    Write-Info 'This window closes by itself.'
    Start-Sleep -Seconds 8
} catch {
    Write-Host ''
    Write-Host ('RECO DID NOT START: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ''
    Write-Host ('Logs: ' + $LogDir)
    Write-Host 'Try "Stop Reco", then "Start Reco" again. If it still fails, send a photo of this window.'
    exit 1
}
exit 0
