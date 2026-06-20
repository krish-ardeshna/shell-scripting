#!/usr/bin/env bash

set -Eeuo pipefail 
IFS=$'\n\t'

SCRIPT_NAME="$(basename "$0")"
OUTPUT_FILE=""
SHOW_ALL=false 

if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    BOLD='\033[1m'
    RESET='\033[0m'
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    CYAN=''
    BOLD=''
    RESET=''
fi

die() {
    echo -e "${RED}[ERROR]${RESET} $*" >&2
    exit 1
}

info() { echo -e "${BLUE}[INFO]${RESET} $*"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
success() { echo -e "${GREEN}[OK]${RESET} $*"; }

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

section() {
    echo
    echo -e "${BOLD}${CYAN}========== $* ==========${RESET}"
}

print_kv() {
    local key="$1"
    local value="$2"
    printf "%-22s %s\n" "$key:" "$value"
}

cleanup() {
    :
}

trap cleanup EXIT
trap 'die "Script failed at line $LINENO."' ERR

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME [options]

Options:
  -a            Show all system information
  -s <file>     Save output to a file
  -h            Show help 

Examples:
  ./$SCRIPT_NAME -a
  ./$SCRIPT_NAME -a -s report.txt
EOF
}

get_hostname() {
    hostname 2>/dev/null || echo "Unknown"
}

get_os_info() {
    if command_exists hostnamectl; then
        hostnamectl 2>/dev/null | awk -F: '
            /Operating System/ { gsub(/^[ \t]+/, "", $2); print $2 }
        '
    elif [[ -r /etc/os-release ]]; then
        . /etc/os-release
        echo "${PRETTY_NAME:-Unknown}"
    else
        echo "Unknown"
    fi
}

get_kernel() { uname -r; }
get_arch() { uname -m; }
get_uptime() { uptime -p 2>/dev/null || awk '{print $1}' /proc/uptime; }
get_load_avg() {
    [[ -r /proc/loadavg ]] && awk '{print $1, $2, $3}' /proc/loadavg || echo "N/A"
}

get_cpu_info() {
    if command_exists lscpu; then 
        lscpu | awk -F: '/Model name/ {gsub(/^[ \t]+/,"", $2); print $2; exit}'
    elif [[ -r /proc/cpuinfo ]]; then
        awk -F: '/model name/ {gsub(/^[ \t]+/,"", $2); print $2; exit}' /proc/cpuinfo
    else
        echo "Unknown"
    fi
}

get_cpu_cores() {
    command_exists nproc && nproc || grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo "N/A"
}

get_memory() {
    command_exists free && free -h | awk '/Mem:/ {print $3 " used / " $2 " total"}' || echo "N/A"
}

get_disk() {
    df -h / | awk 'NR==2 {print $3 " used / " $2 " total (" $5 " used)"}'
}

get_ip_info() {
    if command_exists ip; then 
        ip -4 addr show 2>/dev/null | awk '
            $1=="inet" && $2 !~ /^127\./ {split($2,a,"/"); print a[1]; found=1}
            END {if (!found) print "No active IPv4 found"}
        ' | paste -sd ',' - | sed 's/,/, /g'
    else
        echo "ip command not available"
    fi
}

get_logged_users() {
    whoami 2>/dev/null | awk '{print $1}' | sort -u | paste -sd ', ' - || echo "None"
}

get_process_count() {
    ps -e --no-headers 2>/dev/null | wc -l | tr -d ' '
}

show_report() {
    local report
    report="$(
        {
            section "SYSTEM REPORT"
            print_kv "Hostname"         "$(get_hostname)"
            print_kv "OS"               "$(get_os_info)"
            print_kv "Kernel"           "$(get_kernel)"
            print_kv "Architecture"     "$(get_arch)"
            print_kv "Uptime"           "$(get_uptime)"
            print_kv "Load Average"     "$(get_load_avg)"

            section "HARDWARE"
            print_kv "CPU"              "$(get_cpu_info)"
            print_kv "CPU Cores"        "$(get_cpu_cores)"
            print_kv "Memory"           "$(get_memory)"
            print_kv "Disk /"           "$(get_disk)"
            
            section "USER / NETWORK"
            print_kv "Logged-in Users"  "$(get_logged_users)"
            print_kv "IPv4 Address"     "$(get_ip_info)"
            print_kv "Process Count"    "$(get_process_count)"
        } 2>/dev/null
    )"

    echo "$report"

    if [[ -n "$OUTPUT_FILE" ]]; then
        printf "%s\n" "$report" > "$OUTPUT_FILE"
        success "Saved report to: $OUTPUT_FILE"
    fi
}

show_compact() {
    print_kv "Hostname"         "$(get_hostname)"
    print_kv "OS"               "$(get_os_info)"
    print_kv "Kernel"           "$(get_kernel)"
    print_kv "Uptime"           "$(get_uptime)"
    print_kv "Memory"           "$(get_memory)"
    print_kv "Disk"           "$(get_disk)"
}

while getopts ":as:h" opt; do
    case "$opt" in
        a)  SHOW_ALL=true ;;
        s)  OUTPUT_FILE="$OPTARG" ;;
        h)  usage; exit 0 ;;
        :)  die "Option -$OPTARG requires an argument." ;;
        \?) die "Invalid option: -$OPTARG" ;;
    esac
done

if ! $SHOW_ALL; then
    info "Use -a to show full report. Showing comapct view."
    show_compact
else
    show_report
fi
