# Supporting a Reco demo on the Windows laptop

For whoever helps the presenter (people or Claude) when **Start Reco** and **Stop Reco** aren't enough. The presenter's own steps are in [DEMO-DAY.md](DEMO-DAY.md); setup is in [README.md](README.md).

Notes from the ThinkPad set up in December 2026 are marked **This laptop**.

## What runs where

| Piece | Address | Log (in `%LOCALAPPDATA%\RecoKit\logs`) |
|---|---|---|
| MySQL (XAMPP, MariaDB 10.4) | `127.0.0.1:3306`, user `root`, no password, this PC only | `C:\xampp\mysql\data\mysql_error.log` |
| Backend (Django) | http://localhost:8000 (listens on `[::1]`) | `backend.errors.log` has every request and error |
| Background worker (django-q) | no port | `worker.errors.log` |
| Login app (Angular) | http://localhost:4200 | `login.log` |
| Reco app (React, Vite) | http://localhost:5173 | `app.log` |
| Django admin, including Django Q | http://localhost:8000/admin/ | (backend) |

Other places:

- Code: `C:\Users\admin\Desktop\Reco`, branch `reco-mvp-v3`. The kit is `windows-setup\`.
- Tools: `%LOCALAPPDATA%\RecoKit`. It holds the Python environment (`venv`), Node.js, FFmpeg, the logs, and `run\*.pid` for the apps Start Reco launched.
- Databases: `reco_db` and `celebrate`.

## Start, stop, restart

- The desktop shortcuts are **Start Reco** and **Stop Reco**. From PowerShell in `windows-setup`, run `.\Start-Reco.bat` (add `-NoBrowser` to skip opening the login page) and `.\Stop-Reco.bat`.
- **Start Reco** first stops any leftover backend, worker and web apps. It then starts MySQL, unless an XAMPP MySQL is already running, in which case it uses that one. Next it starts the backend, worker, login app and Reco app, waits until each answers, and opens http://localhost:4200.
- **Restarting one crashed app:** run Start Reco again. It restarts the backend, worker and both web apps and leaves a running MySQL alone.
- **Stop Reco** stops everything, MySQL included.

## Starting each server by hand

Use this only if Start Reco itself fails. Run each command in its own PowerShell window and leave the window open; Ctrl+C stops that server. If Reco is already running, these fail with "port in use". Start MySQL first.

1. **MySQL:** run `Start-Process C:\xampp\xampp-control.exe`, then click **Start** next to MySQL.
2. **Backend:**
   ```powershell
   cd "$HOME\Desktop\Reco\reco-backend"; $env:PYTHONUTF8 = '1'; $env:OPENSEARCH_HOST = '0.0.0.0'; $env:PATH = "$env:LOCALAPPDATA\RecoKit\ffmpeg-9.1-essentials_build\bin;$env:PATH"; & "$env:LOCALAPPDATA\RecoKit\venv\Scripts\python.exe" manage.py runserver "[::1]:8000" --noreload
   ```
3. **Background worker:**
   ```powershell
   cd "$HOME\Desktop\Reco\reco-backend"; $env:PYTHONUTF8 = '1'; $env:OPENSEARCH_HOST = '0.0.0.0'; & "$env:LOCALAPPDATA\RecoKit\venv\Scripts\python.exe" manage.py qcluster
   ```
4. **Login app:**
   ```powershell
   cd "$HOME\Desktop\Reco\reco-login"; $env:NG_CLI_ANALYTICS = 'false'; $env:PATH = "$env:LOCALAPPDATA\RecoKit\node-v18.20.8-win-x64;$env:PATH"; node node_modules\@angular\cli\bin\ng.js serve --port 4200
   ```
5. **Reco app:**
   ```powershell
   cd "$HOME\Desktop\Reco\Reco-Frontend"; $env:PATH = "$env:LOCALAPPDATA\RecoKit\node-v18.20.8-win-x64;$env:PATH"; node node_modules\vite\bin\vite.js --port 5173 --strictPort
   ```

Then open http://localhost:4200. These are the same commands, settings and ports that Start Reco uses, but they run in visible windows instead of hidden ones. Start Reco and Stop Reco don't know about them, so stop them with Ctrl+C.

## Quick health check

```powershell
Get-NetTCPConnection -State Listen | Where-Object LocalPort -in 3306,4200,5173,8000 | Select-Object LocalAddress, LocalPort, OwningProcess
```

You should see four lines: 3306, 8000, 4200 and 5173. To confirm the worker is running, check that `worker.errors.log` contains `Q Cluster ... running` and that the process in `run\worker.pid` is alive.

## MySQL won't start ("RECO DID NOT START: MySQL did not start")

**This laptop:** when Start Reco launched MySQL itself, MySQL died within a second, twice. Nothing about it was logged in MySQL, Windows or the antivirus. The same MySQL started from the **XAMPP Control Panel** worked fine. So:

1. Open the XAMPP Control Panel: `C:\xampp\xampp-control.exe`, or "XAMPP Control Panel" in the Start menu.
2. Click **Start** next to MySQL and wait for it to turn green.
3. Run Start Reco. It uses the running MySQL.

Don't click MySQL **Stop** in the panel during a demo. Leave the panel open; minimizing it is fine.

**Stop Reco stops this MySQL too.** After a Stop Reco, start MySQL from the panel again before running Start Reco.

Other MySQL messages:
- **"ibdata1 must be writable":** another MySQL is already running. Check with `Get-Process mysqld`.
- **"port 3306 in use":** find what holds it with `Get-NetTCPConnection -LocalPort 3306`. If it's an old Reco MySQL, run Stop Reco.
- MySQL's log never records "ready for connections" on this laptop, even when MySQL works. Judge by port 3306 instead.

## Login trouble: stuck on "Checking session...", sent back to login, or a consent loop

- **The Reco app and the Django admin share one login.** Logging out of `/admin` also logs the Reco app out. When that happens, the next screen fails: `POST /api/sessions/` returns 403 in `backend.errors.log`, and the app goes back to consent or login. Fix: log in again at http://localhost:4200.
- Always use `http://localhost` addresses, never `127.0.0.1`. The login app picks its API address from the host name.

## Recommendations stay on "Finding your best PC matches..."

- Normal is about 15–20 seconds, because the backend makes several Claude API calls. In `backend.errors.log`, look for `POST https://api.anthropic.com/v1/messages ... 200 OK` followed by `GET /api/sessions/<id>/recommendations ... 200`.
- Errors about OpenSearch (`0.0.0.0:9200`, `reco_moderation_docs`) are expected and harmless. OpenSearch isn't installed, and Start Reco points it at `0.0.0.0` on purpose so those calls fail fast.
- If answers fail or never arrive, check the internet connection (Wi-Fi or a phone hotspot).

## The laptop restarted

1. Open the XAMPP Control Panel and start MySQL (see above).
2. Double-click **Start Reco**.
3. Log in at http://localhost:4200.

Before the demo: keep the laptop plugged in, and pause Windows Update (Settings → Windows Update → Pause updates) so it doesn't restart on its own. Sleep is fine; everything carries on after waking.

## Screen size

The Reco app sizes itself to the browser window. It's full size in windows of 1440×768 and up, like a MacBook's, and evenly smaller in smaller windows, down to a 12px base.

**This laptop:** the screen is 1920×1080 at 150% scaling, so Chrome has about 1280×600 to work with and the app runs at a 12.5px base. The setting is `--font-size` in `Reco-Frontend\src\styles\theme.css`.

Chrome's zoom (Ctrl + or Ctrl −) has little effect in that range, because the app re-fits itself to the window.

## Django Q (background tasks)

- Open http://localhost:8000/admin/django_q/ and sign in with a Converse admin account (`user_role = 1`, active). Remember that logging out there also logs out the Reco app.
- Start Reco starts the worker and Stop Reco stops it.
- Cron schedules need the `croniter` package, which isn't installed. Daily, hourly and the other preset schedule types work.

## If Claude is helping on this laptop

- Run long-lived commands, such as Start Reco or a manual `qcluster`, in a tab of the app's **Terminal panel** (`run_in_terminal`), not in Claude's own shell. In the packaged desktop app, Claude's shell writes `%LOCALAPPDATA%` to a private copy, so pid files and logs would be invisible to Start Reco and Stop Reco. Processes started there may also stop with the app.
- Closing a Terminal-panel tab after Start Reco finished didn't stop the servers in testing, but leave the tab open anyway.
- MySQL and the logs are readable from Claude's shell. Use the venv's Python for `manage.py`: `%LOCALAPPDATA%\RecoKit\venv\Scripts\python.exe reco-backend\manage.py <command>`.

## Setting up another laptop

- **This laptop:** setup's silent XAMPP install quit at once, with nothing useful in its log. Running the XAMPP installer by hand worked: `%LOCALAPPDATA%\RecoKit\downloads\xampp-windows-x64-8.2.12-0-VS16-installer.exe`, installed into `C:\xampp`. After that, setup carried on.
- Windows only shows the installer's permission prompt in front if you start the installer yourself. If it's started from a background window, the prompt flashes in the taskbar and gives up if nobody answers it.
