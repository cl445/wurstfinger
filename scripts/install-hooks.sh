#!/bin/bash
# Installs git hooks for the Wurstfinger project

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MARKER="# Installed by scripts/install-hooks.sh"

if [ ! -f "$REPO_ROOT/scripts/pre-commit" ]; then
    echo "error: scripts/pre-commit not found"
    exit 1
fi

# Git decides where hooks live: linked worktrees share the main checkout's
# directory, and core.hooksPath can move it.
HOOKS_DIR="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-path hooks)"
HOOK="$HOOKS_DIR/pre-commit"
mkdir -p "$HOOKS_DIR"

# With core.hooksPath=scripts, Git already runs the script itself. Installing
# would replace it with a launcher that calls itself. A symlink to the script,
# on the other hand, is replaced below.
if [ ! -L "$HOOK" ] && [ "$HOOK" -ef "$REPO_ROOT/scripts/pre-commit" ]; then
    echo "Git already runs scripts/pre-commit directly, nothing to install"
    exit 0
fi

if [ -e "$HOOK" ] && [ ! -L "$HOOK" ] && ! grep -qF "$MARKER" "$HOOK"; then
    echo "warning: overwriting existing pre-commit hook"
fi

# A launcher rather than a symlink: every worktree runs its own version of the
# script, and removing the worktree this was installed from breaks nothing.
# Remove first, because writing through an existing symlink would overwrite
# the script it points to.
rm -f "$HOOK"
cat > "$HOOK" << EOF
#!/bin/bash
$MARKER
SCRIPT="\$(git rev-parse --show-toplevel)/scripts/pre-commit"
if [ ! -f "\$SCRIPT" ]; then
    echo "warning: no scripts/pre-commit in this checkout, skipping checks" >&2
    exit 0
fi
exec "\$SCRIPT" "\$@"
EOF
chmod +x "$HOOK"
echo "Installed pre-commit hook to $HOOK"
