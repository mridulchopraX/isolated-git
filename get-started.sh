#!/usr/bin/env bash
#
# One-time setup: builds the image, creates your container and sets up your
# personal GitHub SSH keys and commit signing inside it.
#
#   ./get-started.sh <projects_home_directory> [username]
#
# Safe to run again: existing keys are reused and the container is recreated
# from the freshly built image (keys and git config live outside it).

set -euo pipefail

usage() {
    echo "Usage: $(basename "$0") <projects_home_directory> [username]" >&2
    exit 2
}

resolve_dir() {
    if command -v realpath >/dev/null 2>&1; then
        realpath "$1" 2>/dev/null && return 0
    fi
    (cd "$1" 2>/dev/null && pwd -P)
}

# Resolve this script's folder without readlink -f / realpath, which older
# macOS does not have.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

[ "$#" -ge 1 ] || usage
if [ ! -d "$1" ]; then
    echo "❌ Projects folder '$1' does not exist." >&2
    exit 1
fi
# Docker needs an absolute path for -v, so resolve relative paths and ~.
PROJECT_HOME="$(resolve_dir "$1")"

username="${2:-}"
if [ -z "$username" ]; then
    echo "🔑 Please enter your username (lowercase letters, digits, '.', '_' or '-'):"
    read -r username
fi
username="$(printf '%s' "$username" | tr '[:upper:]' '[:lower:]')"
if ! printf '%s' "$username" | grep -Eq '^[a-z0-9][a-z0-9_.-]*$'; then
    echo "❌ '$username' is not a valid username (it becomes the Docker container name)." >&2
    exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
    echo "❌ Docker is not installed or not on your PATH." >&2
    exit 1
fi
if ! docker info >/dev/null 2>&1; then
    echo "❌ Docker is not running. Start Docker and try again." >&2
    exit 1
fi

IMAGE_NAME="isolated-git"
CONTAINER_NAME="$username-git"

KEYSTORE="$HOME/my-keystore/$username"
SSH_DIR="$KEYSTORE/.ssh"
GIT_CONFIG_DIR="$KEYSTORE/.config/git"

mkdir -p "$SSH_DIR" "$GIT_CONFIG_DIR"
chmod 700 "$SSH_DIR"

# Commit signing now uses an SSH key; offer to remove the old GPG keyring.
if [ -d "$KEYSTORE/.gnupg" ]; then
    echo "🗝️ Found an old GPG keyring at $KEYSTORE/.gnupg. Signing now uses an SSH key, so it is no longer needed."
    printf "   Delete it? This cannot be undone. [y/N] "
    read -r answer
    case "$answer" in
        [yY]|[yY][eE][sS])
            rm -rf "$KEYSTORE/.gnupg"
            echo "   Deleted. Also remove the old GPG key from https://github.com/settings/keys." ;;
        *)
            echo "   Kept. Run cleanup.sh later or delete it yourself." ;;
    esac
fi

echo "🛠️ Building Docker Image..."
docker build -t "$IMAGE_NAME" "$SCRIPT_DIR"

# Recreate the container so it always runs the latest image and mounts the
# projects folder given above. Nothing is lost: keys and git config are mounts.
if docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
    echo "♻️ Replacing existing container '$CONTAINER_NAME'..."
    docker rm -f "$CONTAINER_NAME" >/dev/null
fi

echo "📦 Creating and starting container '$CONTAINER_NAME' (projects: $PROJECT_HOME)..."
docker run -dit \
    -v "$SSH_DIR":/root/.ssh \
    -v "$GIT_CONFIG_DIR":/root/.config/git \
    -v "$PROJECT_HOME":/projects \
    --name "$CONTAINER_NAME" \
    "$IMAGE_NAME" \
    /bin/ash >/dev/null

echo "🔄 Setting up your GitHub account..."
TTY_FLAGS=(-i)
if [ -t 0 ] && [ -t 1 ]; then
    TTY_FLAGS+=(-t)
fi
docker exec "${TTY_FLAGS[@]}" -e GIT_SETUP_USERNAME="$username" "$CONTAINER_NAME" /scripts/setup-git.sh

echo
echo "✅ Setup Complete !!"
echo
echo "Add this to your ~/.zshrc (or ~/.bashrc), then open a new terminal:"
echo
echo "    my-git() { \"$SCRIPT_DIR/run-command.sh\" \"$username\" \"\$@\"; }"
echo
echo "Then run my-git from anywhere inside $PROJECT_HOME, e.g. 'my-git status'."
