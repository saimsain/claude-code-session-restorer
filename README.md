# Claude Code Session Restorer (Windows — Microsoft Store / MSIX & Website Installer)

Restore missing Claude Code sessions in the Claude Desktop **Code** tab after switching Claude accounts on Windows.

## Why this version exists

On Windows 11, where Claude Desktop stores its per-account session cards (`local_*.json`) depends on how you installed the app:

| Install Type | Session Card Path |
| :--- | :--- |
| **Microsoft Store (Newer MSIX)** | `%LOCALAPPDATA%\Claude-Data\claude_*\claude-code-sessions\<accountUuid>\<organizationUuid>` |
| **Microsoft Store (Older MSIX)** | `%LOCALAPPDATA%\Packages\Claude_*\LocalCache\Roaming\Claude\claude-code-sessions\<accountUuid>\<organizationUuid>` |
| **Website Installer (Win32)** | `%APPDATA%\Claude\claude-code-sessions\<accountUuid>\<organizationUuid>` |

This tool automatically scans **all three** locations, backs up your active account's card folder, and copies missing `local_*.json` cards from your previous account into your current account.

## Quick Usage

1. Log into your **new** Claude account in Claude Desktop (and if you have Claude CLI installed, run `claude` -> `/logout` -> `/login` with the new account so `%USERPROFILE%\.claude.json` matches).
2. **Quit Claude Desktop completely** (right-click the Claude icon in the Windows system tray -> **Quit**).
3. Open PowerShell in this folder and run:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\restore-code-tab-sessions.ps1 -ExistingCardsOnly
   ```
   *(Omit `-ExistingCardsOnly` if you also want to generate cards for CLI/VS Code `.jsonl` transcripts in `%USERPROFILE%\.claude\projects`.)*
4. Reopen Claude Desktop and check the **Code** tab.

## Using as a Claude Skill

Drop this folder into your Claude skills directory. `SKILL.md` documents the workflow and flags so Claude can guide you through or execute the restore.

## Safety & Undo

- **Backup first:** Before copying anything, the script backs up your target folder to `<target>.bak.<timestamp>`.
- **Non-destructive:** It never modifies or deletes your source account's cards or your `.jsonl` transcripts.
- **Undo:** Quit Claude Desktop, delete the target folder, and rename the `.bak.<timestamp>` folder back to the original folder name.

## License

MIT
