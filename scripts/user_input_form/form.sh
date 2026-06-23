#!/usr/bin/env bash

set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_NAME="$(basename "$0")"
OUTPUT_FILE="$HOME/Journey/shell-scripting/scripts/user_input_form/submissions.csv"
MAX_ATTEMPTS=3

mkdir -p "$(dirname "$OUTPUT_FILE")"

NAME=""
EMAIL=""
AGE=""
PASSWORD=""
COUNTRY=""

if [[ -t 1 ]]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
    BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; BOLD=''; RESET='';
fi

die()       { echo -e "${RED}[ERROR]${RESET} $*" >&2; exit 1; }
info()      { echo -e "${BLUE}[INFO]${RESET} $*"; }
warn()      { echo -e "${YELLOW}[WARN]${RESET} $*"; }
success()   { echo -e "${GREEN}[OK]${RESET} $*"; }

on_interrupt() {
    echo
    warn "Form cancelled by user (Ctrl+C)."
    exit 130
}

trap on_interrupt INT
trap 'die "Script failed at line $LINENO."' ERR

prompt_validated() {
    local prompt_text="$1"
    local regex="$2"
    local error_msg="$3"
    local __resultvar="$4"
    local attempts=0
    local input=""

    while (( attempts < MAX_ATTEMPTS )); do
        read -r -p "$prompt_text" input
        if [[ "$input" =~ $regex ]]; then
            printf -v "$__resultvar" '%s' "$input"
            return 0
        fi
        attempts=$((attempts + 1))
        warn "$error_msg (attempt $attempts/$MAX_ATTEMPTS)"
    done

    die "Too many invalid attempts for: $prompt_text"
}

get_name() {
    prompt_validated \
        "Enter your name: " \
        '^[A-Za-z][A-Za-z ]{1,49}$' \
        "Name must be letters/spaces only, 2-50 chars." \
        NAME
}

get_email() {
    prompt_validated \
        "Enter your email: " \
        '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$' \
        "Invalid email format." \
        EMAIL
}

get_age() {
    prompt_validated \
        "Enter your age: " \
        '^[0-9]{1,3}$' \
        "Age must be a number (1-3 digits)." \
        AGE

    if (( AGE < 1 || AGE > 120 )); then
        die "Age must be realistic (1-120). Got: $AGE"
    fi
}

get_password() {
    local attempts=0
    local pass1 pass2

    while (( attempts < MAX_ATTEMPTS )); do
        read -r -s -p "Enter password (min 8 chars): " pass1
        echo
        read -r -s -p "Confirm password: " pass2
        echo

        if [[ ${#pass1} -lt 8 ]]; then
            attempts=$((attempts + 1))
            warn "Password too short (attempt $attempts/$MAX_ATTEMPTS)"
            continue
        fi

        if [[ "$pass1" != "$pass2" ]]; then
            attempts=$((attempts + 1))
            warn "Passwords don't match (attempt $attempts/$MAX_ATTEMPTS)"
            continue
        fi

        unset pass1 pass2
        return 0
    done

    die "Too many failed password attempts."
}

get_country() {
    local options=("India" "USA" "UK" "Canada" "Australia" "Japan" "Other")


    local choice 

    echo "Select your country:"
    select choice in "${options[@]}"; do
        if [[ -n "$choice" ]]; then
            COUNTRY="$choice"
            break
        else
            warn "Invlaid selection. Try again."
        fi
    done
}

show_summary()  {
    echo
    echo -e "${BOLD}${CYAN}===== Review Your Submission =====${RESET}"
    printf "%-12s %s\n" "Name:"     "$NAME"
    printf "%-12s %s\n" "Email:"    "$EMAIL"
    printf "%-12s %s\n" "Age:"      "$AGE"
    printf "%-12s %s\n" "Country:"  "$COUNTRY"
    printf "%-12s %s\n" "Password:" "********"
    echo
}

confirm_submission() {
    local answer
    read -r -p "Save this submission? (y/n): " answer
    case "$answer" in
        [Yy]|[Yy][Ee][Ss]) return 0 ;;
        *) warn "Submission discarded."; exit 0;;
    esac
}

save_submission() {
    local file_exists=false
    [[ -f "$OUTPUT_FILE" ]] && file_exists=true

    if ! $file_exists; then
        echo "timestamp,name,email,age,country" > "$OUTPUT_FILE"
    fi

    local ts
    ts="$(date '+%Y-%m-%d %H:%M:%S')"
    echo "${ts},${NAME},${EMAIL},${AGE},${COUNTRY}" >> "$OUTPUT_FILE"

    success "Submission saved to: $OUTPUT_FILE"

    local count
    count=$(tail -n +2 "$OUTPUT_FILE" | wc -l)
    success "Total submissions: $count"
}

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME

Interactive form - prompts for name, email, age, password, country.
Validates each field ith retry (max $MAX_ATTEMPTS attempts).
Saves confirmed submissions to: $OUTPUT_FILE
EOF
}

main() {
    if [[ "${1:-}" == "-h" ]]; then
        usage
        exit 0
    fi

    echo -e "${BOLD}${CYAN}=== User Registration Form ===${RESET}"
    get_name
    get_email
    get_age
    get_password
    get_country

    show_summary
    confirm_submission
    save_submission
}

main "$@"