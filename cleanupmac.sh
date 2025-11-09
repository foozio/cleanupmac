#!/bin/bash
set -e

VERSION="1.0.0"

# CleanupMac - A lightweight macOS cleanup utility
# Safely removes unnecessary caches, logs, and temporary files
# Compatible with macOS Sonoma and later
# Build by: Nuzli Hernawan (https://www.github.com/foozio/cleanupmac)
# Categories:
# - System caches: /Library/Caches (avoids SIP-protected areas)
# - User caches: ~/Library/Caches, ~/Library/Logs
# - Browser caches: Safari, Chrome, Firefox caches
# - Trash: User trash (~/.Trash)
# - Temporary files: /tmp, /private/var/folders/ (deep mode)
# - Old logs: Files >30 days in ~/Library/Logs (deep mode)
#
# Safety: Uses dry-run, confirmation, avoids essential directories

# usage: Print command-line usage information
usage() {
  echo "Usage: $0 [options]"
  echo "Options:"
  echo "  --preview      Dry run mode, show what would be deleted"
  echo "  --deep         Deep clean, including old logs and temp files"
  echo "  --quick        Quick clean, only caches and trash"
  echo "  --browser-only Clean only browser caches"
  echo "  --config FILE  Load custom config file"
  echo "  --install-schedule  Generate and install weekly launchd job"
  echo "  --uninstall-schedule  Remove weekly launchd job"
  echo "  --secure       Use secure deletion (slower, requires srm)"
  echo "  --version      Show version information"
  echo "  --help         Show this help"
}

# Parse arguments
PREVIEW=false
DEEP=false
QUICK=false
BROWSER_ONLY=false
CONFIG_FILE=""
INSTALL_SCHEDULE=false
UNINSTALL_SCHEDULE=false
SECURE=false

while [[ $# -gt 0 ]]; do
  case $1 in
  --preview) PREVIEW=true ;;
  --deep) DEEP=true ;;
  --quick) QUICK=true ;;
  --browser-only) BROWSER_ONLY=true ;;
  --config)
    shift
    CONFIG_FILE="$1"
    ;;
  --install-schedule) INSTALL_SCHEDULE=true ;;
  --uninstall-schedule) UNINSTALL_SCHEDULE=true ;;
  --secure) SECURE=true ;;
  --version) echo "CleanupMac $VERSION"; exit 0 ;;
  --help)
    usage
    exit 0
    ;;
  *)
    echo "Unknown option: $1"
    usage
    exit 1
    ;;
  esac
  shift
done

# Logging setup
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
LOG_FILE=""
log_targets=("/var/log/cleanupmac.log" "$HOME/cleanupmac.log" "$SCRIPT_DIR/cleanupmac.log")
for candidate in "${log_targets[@]}"; do
  if touch "$candidate" 2>/dev/null; then
    LOG_FILE="$candidate"
    break
  fi
done

# log_msg message: Log timestamped message to file (if available) and stdout
if [ -n "$LOG_FILE" ]; then
  log_msg() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" | tee -a "$LOG_FILE"
  }
else
  log_msg() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
  }
fi

# Load config file if specified
if [ -n "$CONFIG_FILE" ]; then
  if [ -f "$CONFIG_FILE" ]; then
    source "$CONFIG_FILE"
    log_msg "Loaded config from $CONFIG_FILE"
  else
    log_msg "Warning: Config file $CONFIG_FILE not found"
  fi
fi

if $QUICK && $DEEP; then
  echo "Cannot combine --quick and --deep. Choose one mode."
  exit 1
fi

# confirm: Prompt user for confirmation unless in preview mode
confirm() {
  if $PREVIEW; then return 0; fi
  read -r -p "Are you sure you want to proceed? (y/N): " response
  if [[ ! $response =~ ^[Yy]$ ]]; then
    echo "Cleanup cancelled."
    exit 0
  fi
}

# check_sudo: Verify sudo is available and passwordless
check_sudo() {
  if ! command -v sudo >/dev/null 2>&1; then
    log_msg "Error: sudo is not available. Required for deep clean."
    exit 1
  fi
  if ! sudo -n true 2>/dev/null; then
    log_msg "Error: sudo requires password or is not configured. Please run 'sudo -v' first or ensure passwordless sudo for deep clean."
    exit 1
  fi
}

# install_schedule: Generate and install launchd plist for weekly cleanup
install_schedule() {
  local plist_dir="$HOME/Library/LaunchAgents"
  local plist_file="$plist_dir/com.cleanupmac.weekly.plist"
  local script_path
  script_path=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")

  mkdir -p "$plist_dir"

  cat > "$plist_file" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.cleanupmac.weekly</string>
    <key>ProgramArguments</key>
    <array>
        <string>$script_path</string>
        <string>--deep</string>
    </array>
    <key>StartCalendarInterval</key>
    <array>
        <dict>
            <key>Weekday</key>
            <integer>0</integer>
            <key>Hour</key>
            <integer>2</integer>
            <key>Minute</key>
            <integer>0</integer>
        </dict>
    </array>
    <key>StandardOutPath</key>
    <string>$HOME/cleanupmac.log</string>
    <key>StandardErrorPath</key>
    <string>$HOME/cleanupmac.log</string>
</dict>
</plist>
EOF

  launchctl unload "$plist_file" 2>/dev/null || true
  launchctl load "$plist_file"
  echo "Weekly cleanup scheduled. Plist installed at $plist_file"
}

# uninstall_schedule: Remove launchd plist
uninstall_schedule() {
  local plist_file="$HOME/Library/LaunchAgents/com.cleanupmac.weekly.plist"
  launchctl unload "$plist_file" 2>/dev/null || true
  rm -f "$plist_file"
  echo "Weekly cleanup unscheduled. Plist removed."
}

# calculate_space target: Calculate space used by target directory in bytes
calculate_space() {
  local target=$1
  if [ ! -e "$target" ]; then
    echo 0
    return
  fi
  local size_kb
  if ! size_kb=$(du -sk "$target" 2>/dev/null | awk 'NR==1 {print $1}'); then
    log_msg "Warning: Failed to calculate space for $target"
    echo 0
    return
  fi
  if [ -z "$size_kb" ]; then
    echo 0
  else
    echo $((size_kb * 1024))
  fi
}

# Function to format bytes to human readable
format_size() {
  local size=$1
  if [ "$size" -ge 1099511627776 ]; then
    echo "$((size / 1099511627776))TiB"
  elif [ "$size" -ge 1073741824 ]; then
    echo "$((size / 1073741824))GiB"
  elif [ "$size" -ge 1048576 ]; then
    echo "$((size / 1048576))MiB"
  elif [ "$size" -ge 1024 ]; then
    echo "$((size / 1024))KiB"
  else
    echo "${size}B"
  fi
}

if stat -f%z / >/dev/null 2>&1; then
  STAT_SIZE_ARGS=(-f%z)
else
  STAT_SIZE_ARGS=(-c%s)
fi

get_file_size() {
  local file=$1
  if [ ! -e "$file" ]; then
    echo 0
    return
  fi
  if ! stat "${STAT_SIZE_ARGS[@]}" "$file"; then
    log_msg "Warning: Failed to get size for $file"
    echo 0
  fi
}

# count_items dir: Count subitems in directory
count_items() {
  local dir=$1
  if [ ! -d "$dir" ]; then
    echo 0
    return
  fi
  find "$dir" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l
}

# list_top_files dir: List top 5 files by size in directory
list_top_files() {
  local dir=$1
  if [ ! -d "$dir" ]; then
    return
  fi
  find "$dir" -type f -exec du -k {} + 2>/dev/null | sort -nr | head -5 | while read -r size file; do
    echo "  $(format_size $((size * 1024))) - $file"
  done
}

# clear_directory dir requires_sudo exclude: Clear contents of dir, optionally with sudo and exclusions
clear_directory() {
  local dir=$1
  local requires_sudo=${2:-}
  local exclude=${3:-}
  if [ ! -d "$dir" ]; then
    log_msg "Warning: Directory $dir does not exist"
    return
  fi
  # Validate path is absolute and within expected directories
  if [[ "$dir" != /* ]]; then
    log_msg "Error: Path $dir is not absolute"
    return
  fi
  # Basic safety check: prevent deletion of root or home
  if [[ "$dir" == "/" || "$dir" == "$HOME" ]]; then
    log_msg "Error: Refusing to clear critical directory $dir"
    return
  fi
  # Check permissions
  if [ "$requires_sudo" != "sudo" ]; then
    if [ ! -w "$dir" ]; then
      log_msg "Warning: No write permission for $dir"
      return
    fi
  fi
  local rm_cmd="rm"
  if $SECURE; then
    if command -v srm >/dev/null 2>&1; then
      rm_cmd="srm"
      log_msg "Using secure deletion for $dir"
    else
      log_msg "Warning: srm not available, falling back to standard rm"
    fi
  fi
  local -a cmd=("find" "$dir" "-mindepth" "1" "-maxdepth" "1")
  if [ -n "$exclude" ]; then
    # exclude is a string like "! -name 'pattern'"
    cmd+=($exclude)
  fi
  cmd+=("-exec" "$rm_cmd" "-rf" "{}" "+")
  if [ "$requires_sudo" = "sudo" ]; then
    if ! sudo "${cmd[@]}"; then
      log_msg "Warning: Failed to clear $dir with sudo (permission error?)"
    fi
  else
    if ! "${cmd[@]}"; then
      log_msg "Warning: Failed to clear $dir (permission error?)"
    fi
  fi
}

# record_savings label amount: Log space savings and update total
record_savings() {
  local label=$1
  local amount=${2:-0}
  if ! [[ $amount =~ ^[0-9]+$ ]]; then
    amount=0
  fi
  if [ "$amount" -lt 0 ]; then
    amount=0
  fi
  if $PREVIEW; then
    log_msg "$label: would save $(format_size "$amount")"
  else
    log_msg "$label: saved $(format_size "$amount")"
  fi
  # Update total_saved via file for thread safety
  local current
  current=$(<"$total_saved_file")
  current=$((current + amount))
  echo "$current" > "$total_saved_file"
}

calculate_old_logs_size() {
  local logs_dir=$1
  if [ ! -d "$logs_dir" ]; then
    echo 0
    return
  fi
  local total=0
  while IFS= read -r -d '' file; do
    local size
    size=$(get_file_size "$file")
    if [[ $size =~ ^[0-9]+$ ]]; then
      total=$((total + size))
    fi
  done < <(find "$logs_dir" -type f -mtime +30 -print0 2>/dev/null)
  echo "$total"
}

# clean_system_caches: Clean /Library/Caches
clean_system_caches() {
  log_msg "Cleaning system caches..."
  # Only clean /Library/Caches, avoid /System/Library/Caches (SIP protected)
  local target="/Library/Caches"
  if [[ " ${CUSTOM_EXCLUDES[*]} " =~ " $target " ]]; then
    log_msg "Skipping excluded directory $target"
    return
  fi
  if [ -d "$target" ]; then
    space_before=$(calculate_space "$target")
    local item_count
    item_count=$(count_items "$target")
    if $PREVIEW; then
      echo "Would delete: $target ($item_count items, size: $(format_size $space_before))"
      if [ "$item_count" -gt 0 ]; then
        echo "Top files by size:"
        list_top_files "$target"
      fi
      record_savings "System caches" "$space_before"
    else
      log_msg "Deleting $item_count items in $target..."
      clear_directory "$target" sudo
      space_after=$(calculate_space "$target")
      saved=$((space_before - space_after))
      record_savings "System caches" "$saved"
    fi
  fi
}

# Function to clean user caches
clean_user_caches() {
  log_msg "Cleaning user caches..."
  user_caches=("$HOME/Library/Caches" "$HOME/Library/Logs")
  for dir in "${user_caches[@]}"; do
    if [[ " ${CUSTOM_EXCLUDES[*]} " =~ " $dir " ]]; then
      log_msg "Skipping excluded directory $dir"
      continue
    fi
    if [ -d "$dir" ]; then
      space_before=$(calculate_space "$dir")
      local item_count
    item_count=$(count_items "$dir")
      if $PREVIEW; then
        echo "Would delete: $dir ($item_count items, size: $(format_size $space_before))"
        if [ "$item_count" -gt 0 ]; then
          echo "Top files by size:"
          list_top_files "$dir"
        fi
        record_savings "User caches $dir" "$space_before"
      else
        log_msg "Deleting $item_count items in $dir..."
        clear_directory "$dir"
        space_after=$(calculate_space "$dir")
        saved=$((space_before - space_after))
        record_savings "User caches $dir" "$saved"
      fi
    fi
  done
}

# Function to clean browser caches
clean_browser_caches() {
  log_msg "Cleaning browser caches..."
  browsers=("com.apple.Safari" "com.google.Chrome" "org.mozilla.firefox")
  for browser in "${browsers[@]}"; do
    dir="$HOME/Library/Caches/$browser"
    if [[ " ${CUSTOM_EXCLUDES[*]} " =~ " $dir " ]]; then
      log_msg "Skipping excluded directory $dir"
      continue
    fi
    if [ -d "$dir" ]; then
      space_before=$(calculate_space "$dir")
      local item_count
    item_count=$(count_items "$dir")
      if $PREVIEW; then
        echo "Would delete: $dir ($item_count items, size: $(format_size $space_before))"
        if [ "$item_count" -gt 0 ]; then
          echo "Top files by size:"
          list_top_files "$dir"
        fi
        record_savings "Browser cache $browser" "$space_before"
      else
        log_msg "Deleting $item_count items in $dir..."
        clear_directory "$dir"
        space_after=$(calculate_space "$dir")
        saved=$((space_before - space_after))
        record_savings "Browser cache $browser" "$saved"
      fi
    fi
  done
}

# Function to empty trash
empty_trash() {
  log_msg "Emptying trash..."
  local target="$HOME/.Trash"
  if [[ " ${CUSTOM_EXCLUDES[*]} " =~ " $target " ]]; then
    log_msg "Skipping excluded directory $target"
    return
  fi
  if [ -d "$target" ]; then
    space_before=$(calculate_space "$target")
    local item_count
    item_count=$(count_items "$target")
    if $PREVIEW; then
      echo "Would empty: $target ($item_count items, size: $(format_size $space_before))"
      if [ "$item_count" -gt 0 ]; then
        echo "Top files by size:"
        list_top_files "$target"
      fi
      record_savings "Trash" "$space_before"
    else
      log_msg "Deleting $item_count items in $target..."
      clear_directory "$target"
      space_after=$(calculate_space "$target")
      saved=$((space_before - space_after))
      record_savings "Trash" "$saved"
    fi
  fi
}

# Function to clean temp files and old logs
clean_temp_logs() {
  if ! $DEEP; then return; fi
  log_msg "Cleaning temporary files and old logs..."
  # Clean /tmp (excluding critical subdirs)
  if [ -d /tmp ]; then
    log_msg "Warning: Excluding critical /tmp subdirectories (.X11-unix, ssh-*) to prevent system issues."
    space_before=$(calculate_space /tmp)
    local item_count
    if $PREVIEW; then
      item_count=$(find /tmp -mindepth 1 -maxdepth 1 ! -name '.X11-unix' ! -name 'ssh-*' 2>/dev/null | wc -l)
      echo "Would delete: /tmp/* (excluding .X11-unix, ssh-*) ($item_count items, size: $(format_size $space_before))"
      record_savings "Temp files" "$space_before"
    else
      item_count=$(find /tmp -mindepth 1 -maxdepth 1 ! -name '.X11-unix' ! -name 'ssh-*' 2>/dev/null | wc -l)
      log_msg "Deleting $item_count items in /tmp..."
      clear_directory /tmp sudo "! -name '.X11-unix' ! -name 'ssh-*'"
      space_after=$(calculate_space /tmp)
      saved=$((space_before - space_after))
      record_savings "Temp files" "$saved"
    fi
  fi
  # Clean /private/var/folders/
  local target="/private/var/folders"
  if [[ " ${CUSTOM_EXCLUDES[*]} " =~ " $target " ]]; then
    log_msg "Skipping excluded directory $target"
  elif [ -d "$target" ]; then
    log_msg "Warning: Clearing $target may affect running applications or system stability."
    space_before=$(calculate_space "$target")
    local item_count
    item_count=$(count_items "$target")
    if $PREVIEW; then
      echo "Would delete: $target/* ($item_count items, size: $(format_size $space_before))"
      if [ "$item_count" -gt 0 ]; then
        echo "Top files by size:"
        list_top_files "$target"
      fi
      record_savings "Var folders" "$space_before"
    else
      log_msg "Deleting $item_count items in $target..."
      clear_directory "$target" sudo
      space_after=$(calculate_space "$target")
      saved=$((space_before - space_after))
      record_savings "Var folders" "$saved"
    fi
  fi
  # Clean old logs >30 days in ~/Library/Logs
  local logs_dir="$HOME/Library/Logs"
  local old_logs_size
  old_logs_size=$(calculate_old_logs_size "$logs_dir")
  if [ "$old_logs_size" -gt 0 ]; then
    if $PREVIEW; then
      echo "Would delete old logs in ~/Library/Logs (size: $(format_size $old_logs_size))"
      record_savings "Old logs" "$old_logs_size"
    else
      if ! find "$logs_dir" -type f -mtime +30 -delete; then
        log_msg "Warning: Failed to delete old logs in $logs_dir"
      fi
      local remaining_old_logs
      remaining_old_logs=$(calculate_old_logs_size "$logs_dir")
      local saved
      saved=$((old_logs_size - remaining_old_logs))
      record_savings "Old logs" "$saved"
    fi
  fi
}

# Custom exclusions from config
CUSTOM_EXCLUDES=()

# Handle scheduling options
if $INSTALL_SCHEDULE; then
  install_schedule
  exit 0
fi

if $UNINSTALL_SCHEDULE; then
  uninstall_schedule
  exit 0
fi

# Main execution
total_saved_file=$(mktemp)
echo 0 > "$total_saved_file"
log_msg "Starting CleanupMac"
confirm

# Check sudo for deep mode (only when not preview)
if $DEEP && ! $PREVIEW; then
  check_sudo
fi

# Warn about secure deletion performance
if $SECURE; then
  log_msg "Warning: Secure deletion enabled, operations will be significantly slower."
fi

# Determine what to clean based on flags
if $BROWSER_ONLY; then
  clean_browser_caches
else
  # Parallelize system and user caches for better performance
  if ! $QUICK; then
    clean_system_caches &
    pid_system=$!
  fi
  clean_user_caches &
  pid_user=$!
  wait "$pid_system" "$pid_user" 2>/dev/null || true
  clean_browser_caches
  empty_trash
  if $DEEP; then
    clean_temp_logs
  fi
fi

# Summary
total_saved=$(<"$total_saved_file")
rm "$total_saved_file"
log_msg "Cleanup completed"
echo "Cleanup completed. Total space saved: $(format_size "$total_saved")"
echo "Check $LOG_FILE for details."
