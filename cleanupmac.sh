#!/bin/bash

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

# Function to print usage
usage() {
  echo "Usage: $0 [options]"
  echo "Options:"
  echo "  --preview      Dry run mode, show what would be deleted"
  echo "  --deep         Deep clean, including old logs and temp files"
  echo "  --quick        Quick clean, only caches and trash"
  echo "  --browser-only Clean only browser caches"
  echo "  --help         Show this help"
}

# Parse arguments
PREVIEW=false
DEEP=false
QUICK=false
BROWSER_ONLY=false

while [[ $# -gt 0 ]]; do
  case $1 in
  --preview) PREVIEW=true ;;
  --deep) DEEP=true ;;
  --quick) QUICK=true ;;
  --browser-only) BROWSER_ONLY=true ;;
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

if $QUICK && $DEEP; then
  echo "Cannot combine --quick and --deep. Choose one mode."
  exit 1
fi

# Logging function
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
LOG_FILE=""
log_targets=("/var/log/cleanupmac.log" "$HOME/cleanupmac.log" "$SCRIPT_DIR/cleanupmac.log")
for candidate in "${log_targets[@]}"; do
  if touch "$candidate" 2>/dev/null; then
    LOG_FILE="$candidate"
    break
  fi
done

if [ -n "$LOG_FILE" ]; then
  log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" | tee -a "$LOG_FILE"
  }
else
  log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
  }
fi

# Confirmation function
confirm() {
  if $PREVIEW; then return 0; fi
  read -p "Are you sure you want to proceed? (y/N): " response
  if [[ ! $response =~ ^[Yy]$ ]]; then
    echo "Cleanup cancelled."
    exit 0
  fi
}

# Function to calculate space in bytes
calculate_space() {
  local target=$1
  if [ ! -e "$target" ]; then
    echo 0
    return
  fi
  local size_kb
  size_kb=$(du -sk "$target" 2>/dev/null | awk 'NR==1 {print $1}')
  if [ -z "$size_kb" ]; then
    echo 0
  else
    echo $((size_kb * 1024))
  fi
}

# Function to format bytes to human readable
format_size() {
  local size=$1
  if [ $size -ge 1099511627776 ]; then
    echo "$((size / 1099511627776))TiB"
  elif [ $size -ge 1073741824 ]; then
    echo "$((size / 1073741824))GiB"
  elif [ $size -ge 1048576 ]; then
    echo "$((size / 1048576))MiB"
  elif [ $size -ge 1024 ]; then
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
  stat "${STAT_SIZE_ARGS[@]}" "$file" 2>/dev/null || echo 0
}

clear_directory() {
  local dir=$1
  local requires_sudo=${2:-}
  if [ ! -d "$dir" ]; then
    return
  fi
  local -a cmd=("find" "$dir" "-mindepth" "1" "-maxdepth" "1" "-exec" "rm" "-rf" "{}" "+")
  if [ "$requires_sudo" = "sudo" ]; then
    sudo "${cmd[@]}" 2>/dev/null || true
  else
    "${cmd[@]}" 2>/dev/null || true
  fi
}

record_savings() {
  local label=$1
  local amount=${2:-0}
  if ! [[ $amount =~ ^[0-9]+$ ]]; then
    amount=0
  fi
  if [ "$amount" -lt 0 ]; then
    amount=0
  fi
  total_saved=${total_saved:-0}
  if $PREVIEW; then
    log "$label: would save $(format_size $amount)"
  else
    log "$label: saved $(format_size $amount)"
  fi
  total_saved=$((total_saved + amount))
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

# Function to clean system caches
clean_system_caches() {
  log "Cleaning system caches..."
  # Only clean /Library/Caches, avoid /System/Library/Caches (SIP protected)
  if [ -d /Library/Caches ]; then
    space_before=$(calculate_space /Library/Caches)
    if $PREVIEW; then
      echo "Would delete: /Library/Caches (size: $(format_size $space_before))"
      record_savings "System caches" "$space_before"
    else
      clear_directory /Library/Caches sudo
      space_after=$(calculate_space /Library/Caches)
      saved=$((space_before - space_after))
      record_savings "System caches" "$saved"
    fi
  fi
}

# Function to clean user caches
clean_user_caches() {
  log "Cleaning user caches..."
  user_caches=("$HOME/Library/Caches" "$HOME/Library/Logs")
  for dir in "${user_caches[@]}"; do
    if [ -d "$dir" ]; then
      space_before=$(calculate_space "$dir")
      if $PREVIEW; then
        echo "Would delete: $dir (size: $(format_size $space_before))"
        record_savings "User caches $dir" "$space_before"
      else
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
  log "Cleaning browser caches..."
  browsers=("com.apple.Safari" "com.google.Chrome" "org.mozilla.firefox")
  for browser in "${browsers[@]}"; do
    dir="$HOME/Library/Caches/$browser"
    if [ -d "$dir" ]; then
      space_before=$(calculate_space "$dir")
      if $PREVIEW; then
        echo "Would delete: $dir (size: $(format_size $space_before))"
        record_savings "Browser cache $browser" "$space_before"
      else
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
  log "Emptying trash..."
  if [ -d ~/.Trash ]; then
    space_before=$(calculate_space ~/.Trash)
    if $PREVIEW; then
      echo "Would empty: ~/.Trash (size: $(format_size $space_before))"
      record_savings "Trash" "$space_before"
    else
      clear_directory "$HOME/.Trash"
      space_after=$(calculate_space ~/.Trash)
      saved=$((space_before - space_after))
      record_savings "Trash" "$saved"
    fi
  fi
}

# Function to clean temp files and old logs
clean_temp_logs() {
  if ! $DEEP; then return; fi
  log "Cleaning temporary files and old logs..."
  # Clean /tmp
  if [ -d /tmp ]; then
    space_before=$(calculate_space /tmp)
    if $PREVIEW; then
      echo "Would delete: /tmp/* (size: $(format_size $space_before))"
      record_savings "Temp files" "$space_before"
    else
      clear_directory /tmp sudo
      space_after=$(calculate_space /tmp)
      saved=$((space_before - space_after))
      record_savings "Temp files" "$saved"
    fi
  fi
  # Clean /private/var/folders/
  if [ -d /private/var/folders ]; then
    space_before=$(calculate_space /private/var/folders)
    if $PREVIEW; then
      echo "Would delete: /private/var/folders/* (size: $(format_size $space_before))"
      record_savings "Var folders" "$space_before"
    else
      clear_directory /private/var/folders sudo
      space_after=$(calculate_space /private/var/folders)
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
      find "$logs_dir" -type f -mtime +30 -delete 2>/dev/null || true
      local remaining_old_logs
      remaining_old_logs=$(calculate_old_logs_size "$logs_dir")
      local saved
      saved=$((old_logs_size - remaining_old_logs))
      record_savings "Old logs" "$saved"
    fi
  fi
}

# Main execution
total_saved=0
log "Starting CleanupMac"
confirm

# Determine what to clean based on flags
if $BROWSER_ONLY; then
  clean_browser_caches
else
  if ! $QUICK; then
    clean_system_caches
  fi
  clean_user_caches
  clean_browser_caches
  empty_trash
  if $DEEP; then
    clean_temp_logs
  fi
fi

# Summary
log "Cleanup completed"
echo "Cleanup completed. Total space saved: $(format_size $total_saved)"
echo "Check $LOG_FILE for details."
