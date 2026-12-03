#!/usr/bin/env bash
#
# Runs a git command inside your isolated container.
#
#   run-command.sh <username> <git arguments...>
#   e.g. run-command.sh alice commit -m "First commit"
#
# Arguments are passed straight to git, so quotes, spaces, $ and other special
# characters in them reach git exactly as you typed them.

set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Usage: $(basename "$0") <username> <git arguments...>" >&2
    exit 2
fi

USERNAME="$1"
shift
CONTAINER_NAME="$USERNAME-git"

# realpath is missing on older macOS (before 13), so fall back to cd + pwd -P.
resolve_dir() {
    if command -v realpath >/dev/null 2>&1; then
        realpath "$1" 2>/dev/null && return 0
    fi
    (cd "$1" 2>/dev/null && pwd -P)
}

if ! docker info >/dev/null 2>&1; then
    echo "❌ Docker is not running. Start Docker and try again." >&2
    exit 1
fi

if ! docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
    echo "❌ Container '$CONTAINER_NAME' does not exist. Run get-started.sh again (your keys are kept)." >&2
    exit 1
fi

if [ "$(docker container inspect -f '{{.State.Running}}' "$CONTAINER_NAME")" != "true" ]; then
    echo "⚙️ Starting the existing container '$CONTAINER_NAME'." >&2
    docker start "$CONTAINER_NAME" >/dev/null
fi

# The projects folder is whatever the container actually mounts at /projects,
# so it always matches the folder you gave get-started.sh on this computer.
PROJECT_HOME="$(docker container inspect \
    -f '{{range .Mounts}}{{if eq .Destination "/projects"}}{{.Source}}{{end}}{{end}}' \
    "$CONTAINER_NAME")"
if [ -z "$PROJECT_HOME" ]; then
    echo "❌ Container '$CONTAINER_NAME' has no /projects mount. Run get-started.sh again." >&2
    exit 1
fi

PROJECT_HOME_REAL="$(resolve_dir "$PROJECT_HOME")" || {
    echo "❌ Projects folder '$PROJECT_HOME' no longer exists. Run get-started.sh again with the right folder." >&2
    exit 1
}
HOST_PWD="$(resolve_dir "$PWD")"

# Map the host working directory onto the container's /projects mount, so
# my-git works from the projects root and from any nested sub-directory.
case "$HOST_PWD" in
    "$PROJECT_HOME_REAL")
        WORKDIR="/projects" ;;
    "$PROJECT_HOME_REAL"/*)
        WORKDIR="/projects/${HOST_PWD#"$PROJECT_HOME_REAL"/}" ;;
    *)
        echo "❌ my-git must be run inside $PROJECT_HOME_REAL (currently in $HOST_PWD)" >&2
        exit 1 ;;
esac

# Only ask Docker for a TTY when we have one, so my-git also works in scripts,
# pipes and IDE terminals.
TTY_FLAGS=(-i)
if [ -t 0 ] && [ -t 1 ]; then
    TTY_FLAGS+=(-t)
fi

export DOCKER_CLI_HINTS=false
exec docker exec "${TTY_FLAGS[@]}" -w "$WORKDIR" "$CONTAINER_NAME" git "$@"
