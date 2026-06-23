#!/usr/bin/env bash

set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_NAME="$(basename "$0")"
PID_FILE="$HOME/Journey/shell-scripting/scripts/reminder_daemon/reminder.pid"
LOG_FILE="$HOME/Journey/shell-scripting/scripts/reminder_daemon/reminder.log"
STREAK_FILE="$HOME/Journey/shell-scripting/scripts/reminder_daemon/streak.csv"

# Intervals in SECONDS
WATER_INTERVAL=$((30 * 60))
EYES_INTERVAL=$((20*60))
POSTURE_INTERVAL=$((30 * 60))
BREAK_INTERVAL=$((45 * 60))
STUDY_INTERVAL=$((50 * 60))
FOCUS_INTERVAL=$((60 * 60))
STRETCH_INTERVAL=$((60 * 60))
MEAL_INTERVAL=$((4 * 60 * 60))

CHECK_INTERVAL=60       # how often the daemon wakes up to check what's due

mkdir -p "$(dirname "$LOG_FILE")"

# CHECK_INTERVAL=60 is new — daemon wakes every 60 sec, checks which reminders are due, fires combined popup if any are. Not constantly polling, not missing windows either.

if [[ -t 1 ]]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
    BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; BOLD=''; RESET=''
fi

die()     { echo -e "${RED}[ERROR]${RESET} $*" >&2; exit 1; }
info()    { echo -e "${BLUE}[INFO]${RESET} $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET} $*"; }
success() { echo -e "${GREEN}[OK]${RESET} $*"; }

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> "$LOG_FILE"
}

command_exists() {
    command -v "$1" &>/dev/null
}

notify() {
    local title="$1"
    local terminal_msg="$2"
    local popup_msg="${3:-$2}"
    local sent=false

    if command_exists powershell.exe; then
        if powershell.exe -Command "Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.MessageBox]::Show('$popup_msg', '$title')" &>/dev/null; then
            sent=true
        fi
    fi

    if ! $sent && command_exists notify-send; then
        if notify-send "$title" "$popup_msg" &>/dev/null; then
            sent=true
        fi
    fi

    echo -e "\a"
    echo -e "${BOLD}${YELLOW}╔══════════════════════════════════════╗${RESET}"
    echo -e "${BOLD}${YELLOW}  🔔 ${title}${RESET}"
    echo -e "${BOLD}${CYAN}  ${terminal_msg}${RESET}"
    echo -e "${BOLD}${YELLOW}╚══════════════════════════════════════╝${RESET}"

    log "Notified: [$title] $popup_msg (popup_sent=$sent)"
}

declare -A LAST_FIRED
declare -A INTERVALS=(
    [water]=$WATER_INTERVAL
    [eyes]=$EYES_INTERVAL
    [posture]=$POSTURE_INTERVAL
    [break]=$BREAK_INTERVAL
    [study]=$STUDY_INTERVAL
    [focus]=$FOCUS_INTERVAL
    [stretch]=$STRETCH_INTERVAL
    [meal]=$MEAL_INTERVAL
)
declare -A MESSAGES=(
    [water]="💧 Drink water"
    [eyes]="👀 20-20-20 rule: look 20ft away for 20 sec"
    [posture]="🪑 Fix your sitting posture"
    [break]="🧍 Stand up, move around"
    [study]="📚 What have you completed in the last cycle?"
    [focus]="🎯 Still on task, or drifted to YouTube/Reddit/Discord?"
    [stretch]="🤸 Stretch wrists, neck, shoulders"
    [meal]="🍽️ Don't skip your meal"
)

init_tracking() {
    local now
    now="$(date +%s)"
    for key in "${!INTERVALS[@]}"; do
        LAST_FIRED["$key"]="$now"
    done
}

check_due() {
    local now due_list=()
    now="$(date +%s)"

    for key in "${!INTERVALS[@]}"; do
        local elapsed=$(( now - LAST_FIRED["$key"] ))
        if (( elapsed >= INTERVALS["$key"] )); then
            due_list+=("$key")
            LAST_FIRED["$key"]="$now"
        fi
    done

    if (( ${#due_list[@]} > 0 )); then
        fire_reminders "${due_list[@]}"
    fi
}

fire_reminders() {
    local types=("$@")
    local terminal_body=""
    local popup_parts=()

    for t in "${types[@]}"; do
        terminal_body+="${MESSAGES[$t]}"$'\n'
        popup_parts+=("${MESSAGES[$t]}")
        log_streak "$t"
    done

    local popup_body
    popup_body="$(IFS=' | '; echo "${popup_parts[*]}")"

    local title="Reminder (${#types[@]})"
    notify "$title" "$terminal_body" "$popup_body"
}

log_streak() {
    local type="$1"
    local today
    today="$(date '+%Y-%m-%d')"
    echo "${today},${type}" >> "$STREAK_FILE"
}

show_streak() {
    if [[ ! -f "$STREAK_FILE" ]]; then
        info "No streak data yet."
        return 0
    fi

    local today
    today="$(date '+%Y-%m-%d')"
    local count
    count=$(grep -c "^${today}," "$STREAK_FILE" 2>/dev/null || echo 0)

    echo -e "${BOLD}${CYAN}=== Today's Streak ($today) ===${RESET}"
    echo "Total reminders acknowledged: $count"
    echo
    echo "Breakdown:"
    grep "^${today}," "$STREAK_FILE" | cut -d',' -f2 | sort | uniq -c | sort -rn
}

start_daemon() {
    if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
        die "Daemon already running (PID $(cat "$PID_FILE"))"
    fi

    init_tracking
    info "Starting reminder daemon (checking every ${CHECK_INTERVAL}s)..."
    log "Daemon started."

    while true; do
        check_due
        sleep "$CHECK_INTERVAL"
    done &

    echo $! > "$PID_FILE"
    success "Daemon started in background (PID $!)"
}

stop_daemon() {
    if [[ ! -f "$PID_FILE" ]]; then
        warn "No PID file found. Daemon may not be running."
        return 0
    fi

    local pid
    pid="$(cat "$PID_FILE")"

    if kill -0 "$pid" 2>/dev/null; then
        kill "$pid"
        rm -f "$PID_FILE"
        success "Daemon stopped (PID $pid)"
        log "Daemon stopped."
    else
        warn "PID $pid not running. Cleaning stale PID file."
        rm -f "$PID_FILE"
    fi
}

status_daemon() {
    if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
        success "Daemon running (PID $(cat "$PID_FILE"))"
    else
        warn "Daemon not running."
    fi
}

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME {start|stop|status|streak|help}

  start     Start reminder daemon in background
  stop      Stop running daemon
  status    Check if daemon is running
  streak    Show today's reminder streak
  help      Show this help
EOF
}

main() {
    case "${1:-}" in
        start)  start_daemon ;;
        stop)   stop_daemon ;;
        status) status_daemon ;;
        streak) show_streak ;;
        help|-h|--help) usage ;;
        *) usage; die "Unknown command: ${1:-<none>}" ;;
    esac
}

main "$@"

# temporarily add this at the very bottom of the file to test:
# notify "Test Title" "Test message body"