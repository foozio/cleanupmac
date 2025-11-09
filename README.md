# CleanupMac

A lightweight, command-line based macOS cleanup utility script that safely removes unnecessary system and user caches, similar to CleanMyMac, but fully CLI-based and lightweight.

**Version:** 1.0.0

## Description

CleanupMac helps free up disk space by clearing caches, logs, temporary files, and emptying trash. It includes safety features like dry-run mode, confirmation prompts, and exclusion of essential directories. Compatible with macOS Sonoma and later.

### Cleanup Categories
- **System caches**: /Library/Caches (avoids SIP-protected areas)
- **User caches**: ~/Library/Caches, ~/Library/Logs
- **Browser caches**: Safari, Chrome, Firefox caches
- **Trash**: User trash (~/.Trash)
- **Temporary files**: /tmp, /private/var/folders/ (deep mode only)
- **Old logs**: Files older than 30 days in ~/Library/Logs (deep mode only)

## Requirements
- macOS Sonoma or later
- Bash (or zsh)
- sudo access for system-level cleaning (required for --deep mode; must be passwordless or pre-authenticated)

## Updates
Check for updates at: https://github.com/foozio/cleanupmac

## Installation
1. Download or clone the script to your desired directory (e.g., ~/Scripts/cleanupmac.sh).
2. Make it executable: `chmod +x cleanupmac.sh`

## Usage
Run the script from the terminal:
```bash
./cleanupmac.sh [options]
```

### Options
- `--preview`: Dry-run mode to show what would be deleted without actually deleting.
- `--deep`: Enable deep clean, including temporary files and old logs.
- `--quick`: Quick clean (user caches, browser caches, and trash only; skips system caches and deep clean items).
- `--browser-only`: Clean only browser caches.
- `--config FILE`: Load custom configuration file.
- `--install-schedule`: Generate and install weekly launchd job.
- `--uninstall-schedule`: Remove weekly launchd job.
- `--secure`: Use secure deletion (slower, requires srm).
- `--help`: Display usage information.

### Examples
- **Dry run**: `./cleanupmac.sh --preview` (Safe preview of actions)
- **Standard cleanup**: `./cleanupmac.sh` (Cleans caches and trash)
- **Deep cleanup**: `./cleanupmac.sh --deep` (Includes temp files and old logs; requires sudo)
- **Quick cleanup**: `./cleanupmac.sh --quick` (Skips sudo-required system caches)
- **Browser only**: `./cleanupmac.sh --browser-only` (Cleans only browser caches)

## Safety Features
- **Dry-run mode**: Use `--preview` to see what will be deleted before confirming.
- **Confirmation prompt**: Requires user confirmation (y/N) before proceeding (skipped in preview mode).
- **Exclusions**: Avoids essential directories like ~/Library/Application Support, system frameworks, and SIP-controlled paths (e.g., /System/Library/Caches).
- **Secure deletion**: Uses `rm -rf` for trash and caches; use `--secure` for secure erase with `srm` (if installed).
- **Logging**: All actions are logged to /var/log/cleanupmac.log (or ~/cleanupmac.log if /var/log is not writable).

## Reporting
After execution, the script displays:
- Total space saved (e.g., "Total space saved: 1.2GiB")
- Log file location for detailed actions.

## Logging
- Logs are written to /var/log/cleanupmac.log if writable, otherwise to ~/cleanupmac.log or a `cleanupmac.log` next to the script.
- Each cleanup action includes before/after sizes and space saved.

## Scheduling
To schedule weekly auto-cleanup (user-level only, as system cleaning requires sudo):

### Automatic Setup
Use the built-in options:
- Install: `./cleanupmac.sh --install-schedule`
- Uninstall: `./cleanupmac.sh --uninstall-schedule`

This will generate and manage the launchd plist with the correct script path.

### Manual Setup
1. Create a plist file: ~/Library/LaunchAgents/com.cleanupmac.weekly.plist
    ```xml
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
        <key>Label</key>
        <string>com.cleanupmac.weekly</string>
        <key>ProgramArguments</key>
        <array>
            <string>/path/to/cleanupmac.sh</string>
            <string>--deep</string>
        </array>
        <key>StartCalendarInterval</key>
        <array>
            <dict>
                <key>Weekday</key>
                <integer>0</integer> <!-- Sunday -->
                <key>Hour</key>
                <integer>2</integer>
                <key>Minute</key>
                <integer>0</integer>
            </dict>
        </array>
        <key>StandardOutPath</key>
        <string>/Users/yourusername/cleanupmac.log</string>
        <key>StandardErrorPath</key>
        <string>/Users/yourusername/cleanupmac.log</string>
    </dict>
    </plist>
    ```
2. Load it: `launchctl load ~/Library/LaunchAgents/com.cleanupmac.weekly.plist`
3. For system-level cleaning, run manually with sudo, as launchd cannot prompt for passwords.

## Configuration
You can create a custom config file to exclude specific directories from cleanup. Use the `--config` option to load it.

Example `cleanupmac.conf`:
```bash
CUSTOM_EXCLUDES=(
  "/path/to/important/cache"
)
```

## Security Notes
- Runs under sudo only when necessary (e.g., for /Library/Caches, /tmp).
- Avoids touching SIP-controlled directories to prevent system instability.
- No secrets or keys are handled; script only deletes caches and temp files.
- Always review in preview mode before running.

## Troubleshooting
- If "sudo" is required, ensure you have admin privileges.
- If directories are empty, space saved will be 0B.
- For issues, check the log file for errors.

## Contributing
This is a simple utility script. Feel free to fork and modify for personal use.

## License
None specified; use at your own risk.
