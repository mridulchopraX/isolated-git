#!/bin/ash
#
# Runs inside the container. Sets up:
#   - an SSH key to authenticate with GitHub   (~/.ssh/id_ed25519.GitHub)
#   - a separate SSH key to sign commits/tags  (~/.ssh/id_ed25519.GitHub-signing)
#   - your git identity and SSH commit signing
#
# Safe to run again: existing keys are reused, config is rewritten in place.

set -e

SSH_DIR=/root/.ssh
AUTH_KEY="$SSH_DIR/id_ed25519.GitHub"
SIGN_KEY="$SSH_DIR/id_ed25519.GitHub-signing"
ALLOWED_SIGNERS="$SSH_DIR/allowed_signers"
SSH_CONFIG="$SSH_DIR/config"

blue()  { printf '\033[34m%s\033[0m\n' "$*"; }
green() { printf '\033[0;32m%s\033[0m\n' "$*"; }

mkdir -p "$SSH_DIR" "$(dirname "$GIT_CONFIG_GLOBAL")"
chmod 700 "$SSH_DIR"
touch "$GIT_CONFIG_GLOBAL"

# --- Identity -----------------------------------------------------------------
default_name="$(git config --global user.name || echo "${GIT_SETUP_USERNAME:-}")"
default_email="$(git config --global user.email || true)"

valid_name()  { [ -n "$1" ] && ! printf '%s' "$1" | grep -q '[[:cntrl:]]'; }
valid_email() { printf '%s' "$1" | grep -Eq '^[^[:space:][:cntrl:]@]+@[^[:space:][:cntrl:]@]+\.[^[:space:][:cntrl:]@]+$'; }

# ask <prompt> <default> <validator> <error>: re-prompts until the answer is
# valid; gives up after 3 tries, or at once if input ends (e.g. the terminal
# closed), so junk is never written to your git config.
ask() {
    tries=0
    while [ "$tries" -lt 3 ]; do
        blue "$1 [$2]: "
        if ! read -r answer; then
            echo "❌ No input received. Nothing was changed." >&2
            exit 1
        fi
        answer="${answer:-$2}"
        if "$3" "$answer"; then
            REPLY="$answer"
            return 0
        fi
        echo "⚠️ $4" >&2
        tries=$((tries + 1))
    done
    echo "❌ Too many invalid answers. Nothing was changed." >&2
    exit 1
}

ask "Enter your name for commits" "$default_name" valid_name \
    "Name must not be empty or contain control characters."
name="$REPLY"

ask "Enter your GitHub email" "$default_email" valid_email \
    "That is not a valid email address (expected something like you@example.com)."
email="$REPLY"

# --- Authentication key -------------------------------------------------------
if [ -f "$AUTH_KEY" ]; then
    echo "🔑 Reusing existing authentication key $AUTH_KEY"
else
    echo "🔑 Generating authentication key (you can set a passphrase)..."
    ssh-keygen -a 256 -t ed25519 -C "$email - $(date +'%m/%d/%Y')" -f "$AUTH_KEY"
fi

# --- Signing key (separate key, no passphrase) --------------------------------
if [ -f "$SIGN_KEY" ]; then
    echo "✍️ Reusing existing signing key $SIGN_KEY"
else
    echo "✍️ Generating commit signing key..."
    ssh-keygen -q -t ed25519 -C "$email" -f "$SIGN_KEY" -N ""
fi
chmod 600 "$AUTH_KEY" "$SIGN_KEY"

# --- SSH config: use the auth key for github.com and the GitHub alias ----------
# Written as a managed block so re-running setup does not add duplicates.
BEGIN_MARK="# >>> isolated-git >>>"
END_MARK="# <<< isolated-git <<<"
if [ -f "$SSH_CONFIG" ]; then
    # Drop the managed block and the old unmanaged "Host GitHub" block.
    awk -v b="$BEGIN_MARK" -v e="$END_MARK" '
        $0 == b { skip = 1; next }
        $0 == e { skip = 0; next }
        skip { next }
        /^Host GitHub$/ { legacy = 1; next }
        legacy && /^[ \t]/ { next }
        { legacy = 0; print }
    ' "$SSH_CONFIG" > "$SSH_CONFIG.tmp"
    mv "$SSH_CONFIG.tmp" "$SSH_CONFIG"
fi
cat >> "$SSH_CONFIG" <<EOF
$BEGIN_MARK
Host github.com GitHub
    HostName github.com
    User git
    IdentityFile $AUTH_KEY
    IdentitiesOnly yes
    StrictHostKeyChecking accept-new
$END_MARK
EOF
chmod 600 "$SSH_CONFIG"

# --- Git config ---------------------------------------------------------------
# Remove leftovers from the old GPG-based setup.
git config --global --unset-all gpg.program 2>/dev/null || true
git config --global --unset-all user.signingkey 2>/dev/null || true

git config --global user.name "$name"
git config --global user.email "$email"
git config --global gpg.format ssh
git config --global user.signingkey "$SIGN_KEY.pub"
git config --global commit.gpgsign true
git config --global tag.gpgsign true
echo "$email namespaces=\"git\" $(cat "$SIGN_KEY.pub")" > "$ALLOWED_SIGNERS"
git config --global gpg.ssh.allowedSignersFile "$ALLOWED_SIGNERS"
# Mounted folders can be owned by another user (e.g. on Linux hosts); this
# container only ever works on your projects, so trust them.
git config --global --replace-all safe.directory '*'

# --- Check signing works ------------------------------------------------------
tmp_repo="$(mktemp -d)"
git -C "$tmp_repo" init -q
git -C "$tmp_repo" commit -q --allow-empty -m "signing test"
if git -C "$tmp_repo" verify-commit HEAD >/dev/null 2>&1; then
    green "✅ Commit signing works."
else
    echo "❌ Commit signing test failed:" >&2
    git -C "$tmp_repo" verify-commit HEAD >&2 || true
    rm -rf "$tmp_repo"
    exit 1
fi
rm -rf "$tmp_repo"

# --- Show keys to add to GitHub -----------------------------------------------
echo
echo "<<< ADD BOTH KEYS AT https://github.com/settings/keys -> New SSH key >>>"
echo
echo "1) Key type: Authentication Key"
green "$(cat "$AUTH_KEY.pub")"
echo
echo "2) Key type: Signing Key"
green "$(cat "$SIGN_KEY.pub")"
echo
echo "After adding them, test with: my-git ls-remote git@github.com:<you>/<repo>.git"
