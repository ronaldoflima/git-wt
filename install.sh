#!/usr/bin/env bash
# git-wt installer
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/ronaldoflima/git-wt/main/install.sh | bash
# Or from a clone:
#   ./install.sh
#
# Flags / env vars:
#   --no-setup           Skip the interactive IDE / copy_globs prompts.
#   --uninstall          Remove the source line from your rc, the install
#                        directory, and the config dir (with confirmation).
#   --keep-install       With --uninstall: keep ~/.local/share/git-wt.
#   --keep-config        With --uninstall: keep ~/.config/wt.
#   --yes                With --uninstall: skip all confirmation prompts.
#   GIT_WT_NO_SETUP=1    Same as --no-setup.
#   GIT_WT_HOME=...      Where to install (default: ~/.local/share/git-wt).
#   GIT_WT_REPO=...      Alternative repo URL.

set -e

REPO_URL="${GIT_WT_REPO:-https://github.com/ronaldoflima/git-wt.git}"
INSTALL_DIR="${GIT_WT_HOME:-$HOME/.local/share/git-wt}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/wt"
CONFIG_FILE="$CONFIG_DIR/config"
NO_SETUP="${GIT_WT_NO_SETUP:-0}"
UNINSTALL=0
KEEP_INSTALL=0
KEEP_CONFIG=0
ASSUME_YES=0
RC_MARKER="# git-wt — https://github.com/ronaldoflima/git-wt"

IDE_CANDIDATES="code cursor code-insiders windsurf zed subl phpstorm idea webstorm pycharm goland clion rubymine nvim vim"
DEFAULT_COPY_GLOBS=".env .env.local .env.testing"

log()  { printf '==> %s\n' "$1"; }
warn() { printf 'warn: %s\n' "$1" >&2; }
err()  { printf 'error: %s\n' "$1" >&2; exit 1; }

parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --no-setup)      NO_SETUP=1 ;;
            --uninstall)     UNINSTALL=1 ;;
            --keep-install)  KEEP_INSTALL=1 ;;
            --keep-config)   KEEP_CONFIG=1 ;;
            --yes|-y)        ASSUME_YES=1 ;;
            -h|--help)
                sed -n '2,18p' "$0" 2>/dev/null || true
                exit 0
                ;;
            *) warn "Unknown argument: $1" ;;
        esac
        shift
    done
}

require_git() {
    command -v git >/dev/null 2>&1 || err "git is required but not installed"
}

# If invoked from a local clone, use that. Otherwise clone the repo.
ensure_install() {
    local script_dir=""
    if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
        script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    fi

    if [ -n "$script_dir" ] && [ -f "$script_dir/wt" ]; then
        INSTALL_DIR="$script_dir"
        log "Using local checkout: $INSTALL_DIR"
        return 0
    fi

    if [ -d "$INSTALL_DIR/.git" ]; then
        log "Updating existing install at $INSTALL_DIR"
        git -C "$INSTALL_DIR" pull --ff-only || warn "Could not fast-forward; keeping current version"
    else
        log "Cloning $REPO_URL into $INSTALL_DIR"
        mkdir -p "$(dirname "$INSTALL_DIR")"
        git clone --depth 1 "$REPO_URL" "$INSTALL_DIR"
    fi

    [ -f "$INSTALL_DIR/wt" ] || err "wt script not found at $INSTALL_DIR/wt after install"
}

# Pick the rc file to wire up.
detect_rc() {
    local shell_name="${SHELL##*/}"
    case "$shell_name" in
        zsh)
            echo "$HOME/.zshrc"
            ;;
        bash)
            if [ -f "$HOME/.bashrc" ]; then
                echo "$HOME/.bashrc"
            else
                echo "$HOME/.bash_profile"
            fi
            ;;
        *)
            echo ""
            ;;
    esac
}

add_source_line() {
    local rc="$1"
    local line=". \"$INSTALL_DIR/wt\""

    [ -f "$rc" ] || touch "$rc"

    if grep -Fq "git-wt/wt" "$rc" 2>/dev/null; then
        log "$rc already sources git-wt — skipping"
        return 0
    fi

    {
        printf '\n# git-wt — https://github.com/ronaldoflima/git-wt\n'
        printf '%s\n' "$line"
    } >> "$rc"
    log "Added source line to $rc"
}

detect_ides() {
    local ide
    for ide in $IDE_CANDIDATES; do
        if command -v "$ide" >/dev/null 2>&1; then
            printf '%s\n' "$ide"
        fi
    done
}

save_config_key() {
    local key="$1" value="$2"
    mkdir -p "$(dirname "$CONFIG_FILE")"
    if [ -f "$CONFIG_FILE" ]; then
        local tmp
        tmp="$(mktemp)"
        grep -v "^${key}=" "$CONFIG_FILE" > "$tmp" || true
        mv "$tmp" "$CONFIG_FILE"
    fi
    printf '%s=%s\n' "$key" "$value" >> "$CONFIG_FILE"
}

# Read one line from a terminal even when this script was piped from curl.
read_tty() {
    local __varname="$1"
    if [ -t 0 ]; then
        read -r "$__varname"
    elif [ -r /dev/tty ]; then
        read -r "$__varname" </dev/tty 2>/dev/null
    else
        return 1
    fi
}

# Confirm we can actually read interactively (some sandboxes report /dev/tty
# readable but raise "Device not configured" on use).
can_read_tty() {
    if [ -t 0 ]; then
        return 0
    fi
    [ -r /dev/tty ] || return 1
    # Touch tty without consuming a line: opening it for read should succeed.
    ( exec 3</dev/tty ) 2>/dev/null
}

interactive_setup() {
    if [ "$NO_SETUP" = "1" ]; then
        return 0
    fi
    if ! can_read_tty; then
        log "Non-interactive shell — skipping setup. Run 'wt config' later."
        return 0
    fi

    echo
    log "Optional setup (you can change these later with 'wt config')"

    # ---- IDE ----
    local ides
    ides="$(detect_ides | tr '\n' ' ')"
    ides="${ides% }"
    if [ -n "$ides" ]; then
        echo
        echo "IDEs detected in PATH: $ides"
        printf "Preferred IDE for 'wt open' (Enter to skip): "
        local ide_input=""
        read_tty ide_input || ide_input=""
        if [ -n "$ide_input" ]; then
            if command -v "$ide_input" >/dev/null 2>&1; then
                save_config_key ide "$ide_input"
                log "Saved ide=$ide_input"
            else
                warn "'$ide_input' is not in PATH — skipping"
            fi
        fi
    else
        echo
        warn "No supported IDE detected in PATH — skipping IDE setup."
    fi

    # ---- copy_globs ----
    echo
    echo "copy_globs controls which files are copied into a new worktree on 'wt add'."
    echo "Default: $DEFAULT_COPY_GLOBS"
    printf "Override copy_globs (space-separated, Enter to keep default): "
    local globs_input=""
    read_tty globs_input || globs_input=""
    if [ -n "$globs_input" ]; then
        save_config_key copy_globs "$globs_input"
        log "Saved copy_globs=$globs_input"
    fi
}

confirm() {
    local prompt="$1" default="${2:-N}" answer=""
    if [ "$ASSUME_YES" = "1" ]; then
        return 0
    fi
    if ! can_read_tty; then
        warn "Non-interactive — refusing '$prompt'. Pass --yes to override."
        return 1
    fi
    case "$default" in
        Y|y) printf '%s [Y/n]: ' "$prompt" ;;
        *)   printf '%s [y/N]: ' "$prompt" ;;
    esac
    read_tty answer || answer=""
    [ -z "$answer" ] && answer="$default"
    case "$answer" in
        y|Y|yes|YES|Yes) return 0 ;;
        *) return 1 ;;
    esac
}

remove_source_line() {
    local rc="$1"
    [ -f "$rc" ] || { log "$rc not found — nothing to remove"; return 0; }
    if ! grep -Fq "$RC_MARKER" "$rc" 2>/dev/null; then
        log "No git-wt source line found in $rc"
        return 0
    fi
    local tmp
    tmp="$(mktemp)"
    awk -v marker="$RC_MARKER" '
        $0 == marker { skip = 2; next }
        skip > 0 { skip--; next }
        { print }
    ' "$rc" > "$tmp"
    mv "$tmp" "$rc"
    log "Removed git-wt source line from $rc"
}

uninstall_main() {
    log "Uninstalling git-wt"

    local rc
    rc="$(detect_rc)"
    if [ -n "$rc" ]; then
        remove_source_line "$rc"
    else
        warn "Could not detect shell rc — skip rc cleanup"
    fi

    if [ "$KEEP_INSTALL" = "0" ] && [ -d "$INSTALL_DIR" ]; then
        if confirm "Remove install directory $INSTALL_DIR?"; then
            rm -rf "$INSTALL_DIR"
            log "Removed $INSTALL_DIR"
        else
            log "Kept $INSTALL_DIR"
        fi
    elif [ "$KEEP_INSTALL" = "1" ]; then
        log "Kept $INSTALL_DIR (--keep-install)"
    fi

    if [ "$KEEP_CONFIG" = "0" ] && [ -d "$CONFIG_DIR" ]; then
        if confirm "Remove config directory $CONFIG_DIR?"; then
            rm -rf "$CONFIG_DIR"
            log "Removed $CONFIG_DIR"
        else
            log "Kept $CONFIG_DIR"
        fi
    elif [ "$KEEP_CONFIG" = "1" ]; then
        log "Kept $CONFIG_DIR (--keep-config)"
    fi

    echo
    log "Done."
    if [ -n "$rc" ]; then
        echo
        echo "Open a new terminal, or run:"
        echo "    source \"$rc\""
    fi
}

main() {
    parse_args "$@"

    if [ "$UNINSTALL" = "1" ]; then
        uninstall_main
        exit 0
    fi

    require_git
    ensure_install

    local rc
    rc="$(detect_rc)"

    if [ -z "$rc" ]; then
        warn "Could not detect your shell rc file."
        echo "Add this line to your shell rc manually:"
        echo
        echo "    . \"$INSTALL_DIR/wt\""
        echo
        exit 0
    fi

    add_source_line "$rc"
    interactive_setup

    echo
    log "Done."
    echo
    echo "Open a new terminal, or run:"
    echo
    echo "    source \"$rc\""
    echo
    echo "Then try:  wt help"
}

main "$@"
