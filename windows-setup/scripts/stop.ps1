<#
  Stops everything Start Reco started: the backend, the django-q worker, the login app,
  the Reco app and MySQL.
  Run it with Stop-Reco.bat (or the "Stop Reco" desktop shortcut).
#>

. (Join-Path $PSScriptRoot 'common.ps1')

try {
    Write-Title 'Stopping Reco'
    Stop-RecoApps
    Write-Ok 'Backend, background worker, login app and Reco app stopped'
    if (Test-Path -LiteralPath $MysqlExe) {
        Stop-Mysql
        Write-Ok 'MySQL stopped'
    }
    Write-Host ''
    Write-Host 'Reco is stopped.' -ForegroundColor Green
    Start-Sleep -Seconds 3
} catch {
    Write-Host ''
    Write-Host ('COULD NOT STOP EVERYTHING: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Restarting the laptop stops everything too.'
    exit 1
}
exit 0
