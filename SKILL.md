---
name: claude-code-session-restorer
description: Restore missing Claude Code sessions in the Claude Desktop "Code" tab on Windows after switching accounts, supporting Microsoft Store (MSIX) and website (Win32) installs.
---

# Claude Code Session Restorer (Windows — MSIX & Win32)

Use this skill when a user says their Claude Code sessions disappeared from the Claude Desktop **Code** tab after switching Claude accounts on Windows.

## Why This Happens

Claude Desktop stores Code-tab session cards (`local_*.json`) in per-account/per-organization folders. Depending on how Claude Desktop was installed on Windows, that folder lives in one of three places:

1. **Microsoft Store / Newer MSIX:** `%LOCALAPPDATA%\Claude-Data\claude_*\claude-code-sessions\<accountUuid>\<organizationUuid>`
2. **Older MSIX:** `%LOCALAPPDATA%\Packages\Claude_*\LocalCache\Roaming\Claude\claude-code-sessions\<accountUuid>\<organizationUuid>`
3. **Website / Win32 Installer:** `%APPDATA%\Claude\claude-code-sessions\<accountUuid>\<organizationUuid>`

## Instructions

1. **Confirm Claude Desktop is completely closed** (including right-clicking the Claude icon in the Windows system tray and clicking **Quit**). Claude Desktop rewrites its session index on exit, so changes made while it is open may be overwritten.
2. **Verify the active account** in `%USERPROFILE%\.claude.json` (`oauthAccount.accountUuid` / `oauthAccount.organizationUuid`). If the user switched accounts in Claude Desktop without updating the CLI, remind them to run `claude` -> `/logout` -> `/login` with the target account (or pass `-AccountUuid` and `-OrganizationUuid` directly).
3. **Run the restore script** from PowerShell:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "<path-to-skill>\restore-code-tab-sessions.ps1"
   ```
   Useful flags:
   - `-ExistingCardsOnly`: Only copy existing `local_*.json` cards from other account folders (recommended when all sessions were created in Claude Desktop).
   - `-AccountUuid <uuid>` / `-OrganizationUuid <uuid>`: Override the target account/org instead of reading `.claude.json`.
   - `-DestRoot <path>`: Target a specific `claude-code-sessions` root folder.
   - `-NoBackup`: Skip creating a `.bak.<timestamp>` backup folder.
   - `-IgnoreRunning`: Run even if `Claude.exe` appears to be running (not recommended).
4. **Reopen Claude Desktop** and check the **Code** tab.
