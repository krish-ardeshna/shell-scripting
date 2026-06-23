#!/usr/bin/env bash

set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_NAME="$(basename "$0")"
SOURCE_DIR=""
DEST_DIR=""
RETAIN_COUNT=6
DRY_RUN=false
LOG_FILE="$HOME/Journey/shell-scripting/scripts/backup_automator/backup.log"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"

mkdir -p "$(dirname "$LOG_FILE")"

if [[ -t 1 ]]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m' 
    BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; BOLD=''; RESET=''
fi

die()       { echo -e "${RED}[ERROR]${RESET} $*" >&2; exit 1; }
info()      { echo -e "${BLUE}[INFO]${RESET} $*"; }
warn()      { echo -e "${YELLOW}[WARN]${RESET} $*"; }
success()   { echo -e "${GREEN}[OK]${RESET} $*"; }

log() {
    local msg="$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $msg"  >> "$LOG_FILE"
}

validate_inputs() {
    [[ -z "$SOURCE_DIR" ]] && die "Source directory required. Use -s <dir>"
    [[ -z "$DEST_DIR" ]]   && die "Destination directory required. Use -d <dir>"
    [[ -d "$SOURCE_DIR" ]]  || die "Source directory does not exist: $SOURCE_DIR"

    if [[ ! -d "$DEST_DIR" ]]; then
        warn "Destination does not exist. Creating: $DEST_DIR"
        mkdir -p "$DEST_DIR" || die "Failed to create destination directory."
    fi
}

perform_backup() {
    local source_basename
    source_basename="$(basename "$SOURCE_DIR")"
    local backup_name="${source_basename}_${TIMESTAMP}.tar.gz"
    local backup_path="${DEST_DIR}/${backup_name}"

    info "Starting backup of: $SOURCE_DIR"
    log "Backup started: $SOURCE_DIR -> $backup_path"

    if $DRY_RUN; then
        warn "[DRY_RUN] Would create: $backup_path"
        warn "[DRY_RUN] Command: tar -czf $backup_path -C $(dirname "$SOURCE_DIR") $source_basename"
        return 0
    fi 

    if tar -czf "$backup_path" -C "$(dirname "$SOURCE_DIR")" "$source_basename" 2>>"$LOG_FILE"; then
        local size
        size="$(du -h "$backup_path" | cut -f1)"
        success "Backup created: $backup_path ($size)"
        log "Backup completed successfully: $backup_path ($size)"
    else
        die "Backup failed. Check log: $LOG_FILE"
    fi 
}

rotate_backups() {
    local backup_count
    backup_count="$(find "$DEST_DIR" -maxdepth 1 -name '*.tar.gz' | wc -l)"

    if (( backup_count <= RETAIN_COUNT )); then
        info "Backup count ($backup_count) within retain limit ($RETAIN_COUNT). No cleanup needed."
        return 0
    fi

    local excess=$(( backup_count - RETAIN_COUNT ))
    info "Rotating backups: removing $excess old backup(s)"

    find "$DEST_DIR" -maxdepth 1 -name '*.tar.gz' -printf '%T@ %p\n' \
        | sort -n \
        | head -n "$excess" \
        | cut -d' ' -f2- \
        | while read -r old_backup; do
            if $DRY_RUN; then
                warn "[DRY RUN] Would delete: $old_backup"
            else
                rm -f "$old_backup"
                log "Rotated out old backup: $old_backup"
                info "Deleted: $old_backup"
            fi
        done
}

cleanup() {
    :
}

trap cleanup EXIT
trap 'die "Script failed at line $LINENO."' ERR

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME -s <source_dir> -d <dest_dir> [options]

Options:
  -s <dir>      Source directory to backup (required)
  -d <dir>      Destination directory for backups (required)
  -r <count>    Number of backups to retain (default: $RETAIN_COUNT)
  -n            Dry run - show what would happen, don't execute 
  -h            Show help

Examples:
  ./$SCRIPT_NAME -s ~/Documents -d ~/Backups
  ./$SCRIPT_NAME -s ~/Documents -d ~/Backups -r 10
  ./$SCRIPT_NAME -s ~/Documents -d ~/Backups -n
EOF
}

while getopts ":s:d:r:nh" opt; do
    case "$opt" in
        s) SOURCE_DIR="$OPTARG" ;;
        d) DEST_DIR="$OPTARG" ;;
        r) RETAIN_COUNT="$OPTARG" ;;
        n) DRY_RUN=true ;;
        h) usage; exit 0 ;;
        :) die "Option -$OPTARG requires an argument." ;;
        \?) die "Invalid option: -$OPTARG" ;;
    esac
done

if ! [[ "$RETAIN_COUNT" =~ ^[1-9][0-9]*$ ]]; then
    die "Retain count must be a positive number, got: $RETAIN_COUNT"
fi

main() {
    validate_inputs

    if $DRY_RUN; then
        warn "DRY RUN MODE - no files will be created or deleted"
    fi

    perform_backup
    rotate_backups

    success "Backup process completed."
    log "Backup script completed"
}

main