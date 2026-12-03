# Personal Git in an Isolated Environment

## Overview

Many developers face the challenge of managing both personal and work GitHub accounts, especially when using company-provisioned laptops. Mixing credentials can lead to security risks or misconfigurations. This project provides a solution by isolating personal Git commands in a secure, Docker-based environment, ensuring that secrets (like SSH keys) are kept separate and your work setup remains untouched.

With this project, you can run personal Git commands safely without worrying about mixing up your work and personal keys or accounts.

![Screenshot 2024-10-02 at 2 48 38 PM](https://github.com/user-attachments/assets/f011f1b0-7d14-4cda-9032-15aae374f05b)


![Screenshot 2024-10-02 at 2 47 58 PM](https://github.com/user-attachments/assets/5718c382-6f64-4b18-a547-fdb1ac80b784)


![Screenshot 2024-10-02 at 2 47 29 PM](https://github.com/user-attachments/assets/b3c26aca-239c-4a9c-9b4c-42b6793b74b6)

## Features

- **Secure Environment**: Personal Git commands run in an isolated Docker container, so your personal keys never mix with your work setup.
- **No Work Setup Disruption**: Your personal Git identity, keys and config live in `~/my-keystore/<username>`, not in your work `~/.ssh` or `~/.gitconfig`.
- **Signed Commits with SSH**: Commits and tags are signed with a dedicated SSH signing key, so GitHub shows them as **Verified**. No GPG needed.
- **Easy Setup and Usage**: One setup script, a one-line `my-git` shell function, and a cleanup script that removes everything again.
- **Works on Any Machine**: macOS (including older versions), Linux and Windows through WSL. Paths with spaces and relative paths are fine.

## Getting Started

### Prerequisites

- Docker installed and running (Docker Desktop on macOS/Windows, Docker Engine on Linux).
- `bash` (macOS's built-in bash 3.2 works). On Windows, run the scripts from WSL.
- A personal GitHub account.

### Installation and Setup

1. **Clone the Project**
   ```bash
   git clone git@github.com:mridulchopraX/isolated-git.git
   ```
2. **Run the Setup Script**
   Pass the folder that holds (or will hold) your personal repositories. Relative paths and `~` are fine.
   ```bash
   cd isolated-git
   ./get-started.sh ~/my-personal-projects [username]
   ```
   The script:
   - builds the `isolated-git` image and (re)creates the `<username>-git` container, mounting your projects folder at `/projects`;
   - asks for your name and GitHub email;
   - creates two SSH keys in `~/my-keystore/<username>/.ssh`: `id_ed25519.GitHub` to authenticate, and `id_ed25519.GitHub-signing` (no passphrase) to sign commits and tags;
   - configures git to sign with the SSH signing key (`gpg.format ssh`) and checks that signing works.

   Re-running it is safe: existing keys are reused and git config is kept in `~/my-keystore/<username>/.config/git`.
3. **Add Both Keys to GitHub**
   At [Settings > SSH and GPG keys](https://github.com/settings/keys), choose **New SSH key** twice:
   - the first key the script prints, with key type **Authentication Key**;
   - the second key, with key type **Signing Key**.
4. **Add the `my-git` Function**
   The script prints the exact line for your machine. Add it to `~/.zshrc` (or `~/.bashrc`) and open a new terminal:
   ```bash
   my-git() { "/path/to/isolated-git/run-command.sh" "<your-username>" "$@"; }
   ```

## Usage
Run `my-git` from your projects folder or any folder inside it:
```bash
my-git clone git@github.com:<you>/<repo>.git
cd <repo>
my-git add .
my-git commit -m "First Commit"
my-git log -1 --show-signature
my-git push origin main
```
Arguments reach git unchanged, so quotes, spaces and `$` in commit messages are safe.

## Cleanup
To remove the container, the image and everything in `~/my-keystore/<username>` (keys, git config, any old GPG keys):
```bash
./cleanup.sh <username>
```
Add `-y` to skip the confirmation. Your projects folder is never touched. Afterwards, delete the keys from GitHub and remove the `my-git` line from your shell config.

## Upgrading from the GPG Version
Run `./get-started.sh` again. It offers to delete the old `~/my-keystore/<username>/.gnupg` folder and replaces the GPG signing config with SSH signing. Add the new signing key to GitHub, and delete the old GPG key there. Replace the old `my-git` function (the one that set `SCRIPTS_HOME`) with the one-liner above.

## What Lives Where

| Item | Location |
| --- | --- |
| Container | `<username>-git`, built from the `isolated-git` image |
| Your projects | The folder you passed to `get-started.sh`, mounted at `/projects` |
| Authentication key | `~/my-keystore/<username>/.ssh/id_ed25519.GitHub` |
| Signing key | `~/my-keystore/<username>/.ssh/id_ed25519.GitHub-signing` |
| Allowed signers | `~/my-keystore/<username>/.ssh/allowed_signers` |
| Git config | `~/my-keystore/<username>/.config/git/config` |

The container holds no data of its own, so `get-started.sh` can recreate it at any time without losing keys or settings.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| `can't cd to /projects/Users/...` or `realpath: ... No such file or directory` | You are on an old version that hardcoded the projects folder. Pull the latest version, rerun `./get-started.sh <projects_folder> <username>`, and update your `my-git` function. |
| `my-git must be run inside <folder>` | `my-git` only works inside the projects folder you gave `get-started.sh`. `cd` into it, or rerun setup with a different folder. |
| `Container '<username>-git' does not exist` | Rerun `./get-started.sh`. Your keys and git config are kept. |
| `Docker is not running` | Start Docker Desktop (or the Docker service on Linux) and try again. |
| `Permission denied (publickey)` on push | Add the **Authentication Key** on GitHub and authorize it for SSO if your organization needs that. |
| Commits show **Unverified** on GitHub | Add the **Signing Key** on GitHub (key type *Signing Key*), and make sure your git email matches a verified email on your GitHub account. |
| Linux: files in your repos are owned by `root` | The container runs git as root. Fix ownership with `sudo chown -R "$USER" <repo>` when needed. |

## Contributions
Feel free to open issues or submit pull requests if you'd like to contribute to this project.
