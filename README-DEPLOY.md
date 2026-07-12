# CPA Stack

Local, repeatable deployment for CLIProxyAPI (CPA) and CPA Manager Plus (CPAMP).

## Current endpoints

- CPAMP panel: http://127.0.0.1:18317/management.html
- CPA API: http://127.0.0.1:8317

## Directory layout

- `apps/`: versioned application binaries. This is replaceable during updates.
- `config/`: local secrets, selected versions, and generated runtime configs. Keep this.
- `data/`: CPA auth files, CPAMP database, and encryption key. Keep this.
- `downloads/`: downloaded release archives. Safe to rebuild.
- `logs/`: runtime logs. Useful for debugging, not required for migration.
- `run/`: PID files. Runtime only, not required for migration.
- `backups/`: archives created by `backup.ps1`.
- `scripts/common.ps1`: shared deployment/update/start/health logic.
- `scripts/auth-proxy-sanitizer.ps1`: removes per-account xAI proxy overrides so imports inherit the global CPA proxy.

The auth proxy sanitizer starts with the stack, scans existing xAI auth files, and watches for new imports. Before removing a `proxy_url` field it stores the original file in `backups/auth-sanitizer/`.

## Daily commands

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\status.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\start.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\stop.ps1
```

## One-click deploy

Fresh install or repair existing install:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\deploy.ps1
```

Use pinned versions:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\deploy.ps1 -CpaVersion v7.2.49 -CpampVersion v1.10.1
```

Use existing `apps/` without downloading again:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\deploy.ps1 -SkipDownload
```

## Bootstrap from GitHub

After this directory is uploaded to GitHub, a new machine can download one script and let it clone/pull the repo, create local secrets, download CPA/CPAMP, and start services.

Run this from any directory after replacing the repo URL:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1 -RepoUrl https://github.com/YOUR_NAME/YOUR_REPO.git
```

Install to a custom directory:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1 -RepoUrl https://github.com/YOUR_NAME/YOUR_REPO.git -InstallDir D:\cpa-stack
```

Use a branch and pinned versions:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1 -RepoUrl https://github.com/YOUR_NAME/YOUR_REPO.git -Branch main -CpaVersion v7.2.49 -CpampVersion v1.10.1
```

Import existing Codex/CPA auth files during first setup:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1 -RepoUrl https://github.com/YOUR_NAME/YOUR_REPO.git -AuthSource C:\path\to\auth-files
```

`bootstrap.ps1` is safe to rerun. If the target directory is already a git repo, it runs `git fetch`, `git checkout`, and `git pull --ff-only`, then calls `deploy.ps1`.

## Modular update

Update both CPA and CPAMP to latest GitHub releases, preserving `config/` and `data/`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\update.ps1
```

Update to specific versions:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\update.ps1 -CpaVersion v7.2.49 -CpampVersion v1.10.1
```

The update flow downloads new releases into `apps/`, writes `config/versions.json`, regenerates runtime configs, and restarts services only if they were already running. It does not delete `config/` or `data/`.

## Migration

Before moving machines, create a backup:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\judong\cpa-stack\backup.ps1
```

Copy either the whole `C:\Users\judong\cpa-stack` directory or at minimum:

- `config/`
- `data/`
- `scripts/`
- `deploy.ps1`, `update.ps1`, `start.ps1`, `stop.ps1`, `status.ps1`, `backup.ps1`
- `README-DEPLOY.md`

If `apps/` was copied too, run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1 -SkipDownload
```

If `apps/` was not copied, run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\deploy.ps1
```

## Health check

```powershell
. C:\Users\judong\cpa-stack\scripts\common.ps1
Test-CpaStackHealth | Format-List
```

Expected result:

- `PanelStatus`: 200
- `ModelsStatus`: 200
- `ManagerConfigStatus`: 200

## GitHub upload checklist

- Commit `bootstrap.ps1`, deployment scripts, `scripts/common.ps1`, `.gitignore`, `README-DEPLOY.md`, and `config/secrets.example.ps1`.
- Do not commit `config/secrets.ps1`, `config/cpa.config.yaml`, `secrets.txt`, `apps/`, `data/`, `downloads/`, `logs/`, `run/`, or `backups/`.
- On a brand new machine, use `-AuthSource` or manually place auth files in `data/cpa/auth/`; otherwise CPA can start but may not have usable accounts.

## Notes

- Keep `config/secrets.ps1` private. It contains local management/API keys.
- Keep `data/cpa/auth/` and `data/cpamp/` when migrating. Losing these is what usually breaks login and manager state.
- Old directories `cpa/`, `cpamp/`, and `cpamp-data/` are no longer the primary deployment path. They are left in place as a rollback reference.
