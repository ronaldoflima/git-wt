#!/usr/bin/env bash
# git-wt installer
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/ronaldoflima/git-wt/main/install.sh | bash
# Or from a clone:
#   ./install.sh

set -e

REPO_URL="${GIT_WT_REPO:-https://github.com/ronaldoflima/git-wt.git}"
INSTALL_DIR="${GIT_WT_HOME:-$HOME/.local/share/git-wt}"

log()  { printf '==> %s\n' "$1"; }
warn() { printf 'warn: %s\n' "$1" >&2; }
err()  { printf 'error: %s\n' "$1" >&2; exit 1; }

require_git() {
    command -v git >/dev/null 2>&1 || err "git is required but not installed"
}

# If invoked from a local clone, use that. Otherwise clone the repo.
ensure_install() {
    local script_dir=""
    # When piped from curl, BASH_SOURCE may be empty or "/dev/fd/...".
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

main() {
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

    log "Done."
    echo
    echo "Open a new terminal, or run:"
    echo
    echo "    source \"$rc\""
    echo
    echo "Then try:  wt help"
}

main "$@"
