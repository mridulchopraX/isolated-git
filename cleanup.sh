#!/usr/bin/env bash
#
# Removes everything get-started.sh created for a user:
#   - the Docker container <username>-git
#   - the isolated-git image (only if no other user's container still uses it)
#   - the keystore ~/my-keystore/<username>: SSH keys, git config, old GPG keys
#
#   ./cleanup.sh [username] [-y]
#
# Your projects folder and its repositories are NOT touched.

set -euo pipefail

IMAGE_NAME="isolated-git"
assume_yes=false
username=""

for arg in "$@"; do
    case "$arg" in
        -y|--yes) assume_yes=true ;;
        -h|--help)
            echo "Usage: $(basename "$0") [username] [-y]"
            exit 0 ;;
        *) username="$arg" ;;
    esac
done

if [ -z "$username" ]; then
    echo "🔑 Enter the username to clean up:"
    read -r username
fi
username="$(printf '%s' "$username" | tr '[:upper:]' '[:lower:]')"
if ! printf '%s' "$username" | grep -Eq '^[a-z0-9][a-z0-9_.-]*$'; then
    echo "❌ '$username' is not a valid username." >&2
    exit 1
fi

CONTAINER_NAME="$username-git"
KEYSTORE_ROOT="$HOME/my-keystore"
KEYSTORE="$KEYSTORE_ROOT/$username"

docker_ok=false
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    docker_ok=true
fi

echo "This will permanently delete:"
if $docker_ok && docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
    echo "  • Docker container  $CONTAINER_NAME"
fi
if $docker_ok && docker image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
    echo "  • Docker image      $IMAGE_NAME (if no other container uses it)"
fi
if [ -d "$KEYSTORE" ]; then
    echo "  • Keystore          $KEYSTORE"
    echo "    (SSH auth + signing keys, git config, any old GPG keys)"
fi
$docker_ok || echo "  ⚠️ Docker is not running, so the container and image will be left alone."

if ! $assume_yes; then
    printf "This cannot be undone. Continue? [y/N] "
    read -r answer
    case "$answer" in
        [yY]|[yY][eE][sS]) ;;
        *) echo "Cancelled."; exit 0 ;;
    esac
fi

if $docker_ok; then
    if docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
        docker rm -f "$CONTAINER_NAME" >/dev/null
        echo "🗑️ Removed container $CONTAINER_NAME"
    fi
    if docker image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
        if [ -z "$(docker ps -aq --filter "ancestor=$IMAGE_NAME")" ]; then
            docker rmi "$IMAGE_NAME" >/dev/null
            echo "🗑️ Removed image $IMAGE_NAME"
        else
            echo "ℹ️ Kept image $IMAGE_NAME: other users' containers still use it."
        fi
    fi
fi

if [ -d "$KEYSTORE" ]; then
    # On Linux hosts, files created inside the container are owned by root, so
    # fall back to deleting them from a throwaway container.
    if ! rm -rf "$KEYSTORE" 2>/dev/null; then
        if $docker_ok; then
            docker run --rm -v "$KEYSTORE":/keystore alpine:latest \
                sh -c 'rm -rf /keystore/* /keystore/.[!.]* /keystore/..?*' || true
            rm -rf "$KEYSTORE"
        else
            echo "❌ Could not delete $KEYSTORE. Delete it manually (it may need sudo)." >&2
            exit 1
        fi
    fi
    echo "🗑️ Removed keystore $KEYSTORE"
    rmdir "$KEYSTORE_ROOT" 2>/dev/null || true
fi

echo
echo "✅ Cleanup complete. To finish:"
echo "  • Delete this user's keys at https://github.com/settings/keys"
echo "  • Remove the my-git function from your ~/.zshrc or ~/.bashrc"
