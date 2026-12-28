# Preliminary Installation Tutorial

This tutorial prepares one Mac, using your own account, for the build. It is part of the specification (`SPEC.md`, SET-1). Complete every step before starting the builder.

It has not yet been run on a clean Mac. Where a command fails, correct this file before continuing.

## What you will have

| Item | Purpose |
| --- | --- |
| A public GitHub repository named `stat-calcs` | Holds the specification and, later, the product |
| `~/stat-calcs-local` | Holds certificates, measurements and comparison files |
| A limited GitHub token | Used by the builder |

Allow plenty of free disk space. The Rust, proof and monitoring tools are large.

## Step 1: Install Homebrew and the shared tools

Run these in Terminal, in your administrator account. Install Homebrew first, from <https://brew.sh>.

```bash
brew install bash git gh python@3.13 pipx
brew install maxima mkcert testssl gitleaks
brew install elan-init opam prometheus grafana
xcode-select --install
```

Check the two versions that matter most. Bash must be 5.0 or later, and Python 3.12 or later.

```bash
"$(brew --prefix)/bin/bash" --version
"$(brew --prefix)/bin/python3.13" --version
```

## Step 2: Create the repository

Create a public repository named `stat-calcs` on GitHub, with no starting files. Then add the four documents, replacing `YOUR-ACCOUNT` with your GitHub name.

```bash
gh auth login
mkdir -p ~/sourceCode/stat-calcs
cd ~/sourceCode/stat-calcs
git init -b main
```

Copy `CONSTITUTION.md`, `SPEC.md`, `SETUP.md` and `START.md` into that folder, and `verify-setup.sh` and `runtime.sh` into a `scripts` folder inside it. `runtime.sh` comes from the standards checker repository (Apache-2.0). Then run:

```bash
chmod +x scripts/verify-setup.sh
git add CONSTITUTION.md SPEC.md SETUP.md START.md scripts
git commit -m "Add the constitution, specification, set-up tutorial and prompts"
git remote add origin https://github.com/YOUR-ACCOUNT/stat-calcs.git
git push -u origin main
```

## Step 3: Create the local folder and certificates

This folder sits outside the repository. It holds the certificates, the measurements and, at the end, the comparison files.

```bash
mkdir -p ~/stat-calcs-local/inputs ~/stat-calcs-local/outputs
mkdir -p ~/stat-calcs-local/verdicts ~/stat-calcs-local/measurements
mkdir -p -m 700 ~/stat-calcs-local/tls
mkcert -install
cd ~/stat-calcs-local/tls
mkcert -cert-file server.pem -key-file server-key.pem localhost 127.0.0.1 ::1
mkcert -cert-file next.pem -key-file next-key.pem localhost 127.0.0.1 ::1
cp "$(mkcert -CAROOT)/rootCA.pem" .
```

The second certificate is for testing reload (TLS-3).

## Step 4: Install Claude Code and the standards plugins

```bash
curl -fsSL https://claude.ai/install.sh | bash
echo 'export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"' >> ~/.zprofile
source ~/.zprofile
claude
```

Sign in when asked, then leave Claude Code. Install the three plugins, each from its release tag:

```bash
cd ~
git clone https://github.com/JonBelinfante/deterministic-standards-checker dsc
cd dsc
py="$(brew --prefix)/bin/python3.13"

git checkout python-v1.1.0
make -C python plugin-install PYTHON="$py"
make -C python py-build PYTHON="$py"

git checkout v1.2.0
make -C bash plugin-install PYTHON="$py"
make -C bash py-build PYTHON="$py"

git checkout markdown-v0.4.0
make -C markdown plugin-install PYTHON="$py"
make -C markdown py-build PYTHON="$py"

shasum -a 256 python/dist/pythoncheck.pyz bash/dist/bashcheck.pyz markdown/dist/markdowncheck.pyz
claude plugin list
```

The checksums must be:

| File | SHA-256 |
| --- | --- |
| `pythoncheck.pyz` | `eaa5c3b7d330fea2fde543739ca5eae36a562c7bac44e252f0813700b1a36014` |
| `bashcheck.pyz` | `cf6ee3a822232b5f069886c5be475af1a9f4663cdd88c19620ad5c672d031012` |
| `markdowncheck.pyz` | `02eab53b7865d0172a7d5f1b5a674fcdf8f342b62e498ed10bdc2f84956c92ab` |

Compare them with each release page as well. All three plugins must be listed and enabled.

## Step 5: Install the build and proof tools

### Rust

```bash
brew --prefix
"$(brew --prefix)/bin/pipx" install lizard
"$(brew --prefix)/bin/pipx" ensurepath
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
rustup toolchain install stable nightly
rustup component add llvm-tools-preview rustfmt clippy
cargo install --locked cargo-llvm-cov cargo-mutants cargo-fuzz cargo-audit cargo-deny samply
```

### Proof tools

These follow the Aeneas build instructions and take the longest.

```bash
elan default stable
opam init -y
opam switch create 5.3.0
eval "$(opam env)"
git clone https://github.com/AeneasVerif/aeneas ~/aeneas
cd ~/aeneas
opam install ./src --deps-only --with-test -y
make setup-charon
make build
git rev-parse HEAD
cat charon-pin
cat backends/lean/lean-toolchain
```

The last three commands show the Aeneas commit, the Charon commit and the Lean version. The builder reads them from `~/aeneas` and records them in `config/tools.yaml` (BLD-5), so note them only as a backup. Do not update `~/aeneas` after building it.

## Step 6: Create the builder's GitHub token

On GitHub, create a **fine-grained token** limited to `stat-calcs`, with these permissions:

| Permission | Access |
| --- | --- |
| Contents | Read and write |
| Issues | Read and write |
| Pull requests | Read and write |
| Commit statuses | Read and write |
| Workflows | Read and write |
| Actions | Read |

Do not grant **Administration**. Store the token in your password manager. Then let Git use whichever GitHub login is active:

```bash
gh auth setup-git
```

The builder's terminal sets the token as `GH_TOKEN`, which replaces your own login in that terminal only. Do not run `gh auth login` with it.

The builder runs in your macOS account, so it can reach whatever you can. The token and Claude Code's permission prompts are barriers, not isolation.

## Step 7: Sign your approval

This records that you, not an agent, approved what is to be built. Create a signing key **with a passphrase**, and do not add it to `ssh-agent` or the Keychain:

```bash
cd ~/sourceCode/stat-calcs
git switch main
git pull
ssh-keygen -t ed25519 -f ~/.ssh/array-stats-owner
mkdir -p config
echo "YOUR-EMAIL $(cat ~/.ssh/array-stats-owner.pub)" > config/allowed_signers
git add config/allowed_signers
git commit -m "Add the owner's signing key"
git config gpg.format ssh
git config user.signingkey ~/.ssh/array-stats-owner.pub
git config gpg.ssh.allowedSignersFile config/allowed_signers
git tag -s spec-approved -m "I approve the constitution and specification"
git push origin main spec-approved
git tag -v spec-approved
```

The last command must report a good signature. Run these yourself, outside Claude Code.

## Step 8: Prepare GitHub

In `claude`, run `/install-github-app` and select `stat-calcs`. It sets up Claude's access for the final review (DEP-10).

In the repository settings:

- Restrict pull request creation to collaborators.
- Turn on GitHub Pages when the documentation page first exists.
- When the builder asks (ticket AS-04), protect `main`: require a pull request and the status checks, block force pushes and do not allow bypassing.
- For the Claude review check, choose the app that reports it as its required source.

## Step 9: Check and sign off the set-up

`scripts/verify-setup.sh` checks the set-up and writes a report. It changes nothing in the set-up. Open a new Terminal window, paste the token from step 6 after the first command, and then run the script.

```bash
read -rs GH_TOKEN && export GH_TOKEN
cd ~/sourceCode/stat-calcs
git switch main && git pull --tags
REPOSITORY=JonBelinfante/stat-calcs \
  LOCAL_DIR="$HOME/stat-calcs-local" \
  "$(brew --prefix)/bin/bash" scripts/verify-setup.sh
```

The run must end with `RESULT PASS`. For any `FAIL` line, correct the step it belongs to and run the check again. Do not edit the script or the report to get a pass. Then close that window, so that your own GitHub login applies again.

The script cannot check these, so confirm each yourself:

- Pull request creation is restricted to collaborators, and the Claude app is installed on the repository (step 8).
- Your Claude plan's usage limits are enough to start.

### Sign off

Signing this tag records that the report passed and that you confirmed the list above. It carries the report.

```bash
cd ~/sourceCode/stat-calcs
git tag -s setup-complete -F ~/setup-report.txt main
git push origin setup-complete
git tag -v setup-complete
```

**Set-up is complete only when the last command reports a good signature.**

## Step 10: Start the build

1. Plug the Mac in, and keep it awake by running `caffeinate -dims` in a separate Terminal window.
2. Check your Claude plan's usage limits.
3. Follow the first prompt in `START.md`.

## Step 11: Check the guardrails yourself

When you approve the locked record (after AS-04a), save your own copy of the checksums:

```bash
cd ~/sourceCode/stat-calcs
git fetch
git show origin/build:config/locked.sha256 > ~/array-stats-locked.sha256
```

Before you merge, check that the files still match:

```bash
git switch --detach origin/build
shasum -a 256 -c ~/array-stats-locked.sha256
git switch build
```

Every line must say `OK`. Then read the output of `verify-release.sh`, which must end with `COMPLETE`. Run the showcase from the README, record your finding in a pull request comment, and merge it. Then sign your acceptance on the merge commit:

```bash
git switch main && git pull
git tag -s accepted -m "I accept the product"
git push origin accepted
```

## During the build

You are needed only when a ticket is marked **Blocked**, to approve the locked record after AS-04a (step 11), to have the model written at AS-40a, and to merge at the end.

### The independent model

When AS-40a is Blocked, follow the second prompt in `START.md`. When the comparison passes and the builder asks, merge the model and push it, in your own terminal:

```bash
cd ~/sourceCode/stat-calcs
git switch build
git fetch ~/sourceCode/stat-calcs-model model
git merge --no-ff FETCH_HEAD -m "Add the independent model"
git push origin build
```

### CPU and heat measurements

When the builder asks during the volume tests (OBS-13), run this yourself. Stop it with `Control-C` when the test ends.

```bash
sudo powermetrics --samplers cpu_power,thermal -i 5000 -o ~/stat-calcs-local/measurements/powermetrics.txt
```

Use a new file name for each test run, so that earlier results are kept.
