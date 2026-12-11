# Reco on a Windows laptop

This folder sets up and runs the whole Reco stack on one Windows 10 or 11 laptop: the login app, the Reco app, the Django backend, its django-q worker for background tasks, and MySQL (from XAMPP). Everything uses the same `localhost` addresses and the same keys as the Mac, so nothing in the code or `.env` changes.

For the person giving the demo, see [DEMO-DAY.md](DEMO-DAY.md). For whoever supports them on the day, see [DEMO-DAY-SUPPORT.md](DEMO-DAY-SUPPORT.md).

## What you need

- Windows 10 or 11, 64-bit, with permission to install software. Windows asks you to confirm twice: for XAMPP, and for the Visual C++ runtime if it's missing.
- About 10 GB free on C:.
- Internet. Setup downloads about 1.5 GB, and demos need it for Claude's answers.
- `Reco-ThinkPad-Private.zip` from the Mac. It holds the API keys, copies of both databases and the voice model, so it is never in git.

## 1. On the Mac: make the private bundle

```bash
windows-setup/mac/make-private-bundle.sh
```

This writes `~/Downloads/Reco-ThinkPad-Private.zip`. Copy it to the laptop's Downloads folder with a USB stick. Don't email it or upload it anywhere.

## 2. On the laptop: get the code

In PowerShell, install Git if the laptop doesn't have it, then open a new PowerShell window:

```powershell
winget install --id Git.Git -e
```

```powershell
git clone -b reco-mvp-v3 https://github.com/tanujbsharp/Reco-UX.git $HOME\Reco
```

## 3. Run setup

Double-click `Reco\windows-setup\1-Setup-Reco.bat`, and click **Yes** when Windows asks for permission. It takes 20 to 40 minutes:

1. Checks the PC.
2. Unpacks the private bundle and puts `.env` in place.
3. Installs the Microsoft Visual C++ runtime, if it's missing.
4. Installs XAMPP into `C:\xampp`.
5. Starts MySQL, limited to this PC, and imports `reco_db` and `celebrate`.
6. Installs Python 3.13 and the backend packages, pinned to the Mac's versions.
7. Sets up FFmpeg and the voice model, then tests speech-to-text.
8. Sets up Node.js 18 and installs both web apps' packages.
9. Checks the backend against the databases.
10. Puts **Start Reco** and **Stop Reco** on the desktop.

Every download comes from its official site and is checked against a pinned checksum. If a step fails, setup says what to do. Run it again afterwards and it skips the steps that finished.

## 4. Test it once

Double-click **Start Reco**. After a minute or two the login page opens at `http://localhost:4200`. Log in and run a full demo, including voice.

## Later

- New code: run `git pull` in `$HOME\Reco`, then run setup again.
- Fresh databases from the Mac: make a new bundle, copy it to Downloads, and run setup again. It re-imports a database when its copy has changed, which replaces anything saved on the laptop since.

## Where things are

| What | Where |
|---|---|
| Python environment, Node.js, FFmpeg, downloads | `%LOCALAPPDATA%\RecoKit` |
| Logs for setup and each app | `%LOCALAPPDATA%\RecoKit\logs` |
| MySQL | `C:\xampp`, accepting connections from this PC only |
| API keys | `.env` in the Reco folder (git ignores it) |
| Unpacked bundle | `windows-setup\private` (git ignores it) |
| Voice model | `%USERPROFILE%\.cache\whisper\base.pt` |

## Troubleshooting

Run these from a terminal in the `windows-setup` folder:

- Setup can't find the bundle: it opens a file picker. Or run `1-Setup-Reco.bat -Bundle D:\Reco-ThinkPad-Private.zip`.
- A download keeps failing its checksum: `1-Setup-Reco.bat -NoHashCheck`.
- Start the databases over from the bundle: `1-Setup-Reco.bat -ReimportDatabases`.
- A port is in use: Start Reco names the program holding it. Close that program (for example, a MySQL service in `services.msc`).
- Background tasks don't run: Start Reco warns if the django-q worker didn't start, and Reco still works without it. The worker's log is `worker.errors.log` in the logs folder. Its tasks show in the Django admin (`http://localhost:8000/admin/`, under Django Q).
- Anything else: the logs folder has the full output of every step and app.

## How it differs from the Mac

- The backend runs in its own Python environment (`RecoKit\venv`), not a system-wide Python.
- OpenSearch isn't installed, as on the Mac, and Reco works without it. Start Reco points `OPENSEARCH_HOST` at `0.0.0.0` for the backend process only. Windows rejects that address at once, where a refused `localhost` connection takes about 2 seconds on Windows and Reco tries OpenSearch on most requests.
- The backend listens on the loopback address that Windows lists first for `localhost` (usually `::1`). Node and the browser use that one too.
