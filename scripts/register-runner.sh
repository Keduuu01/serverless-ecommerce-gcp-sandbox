#!/usr/bin/env bash
# Runs on the VM (called by setup.sh): <repo> <registration-token> <runner-version>
set -euo pipefail
if [ -f "$HOME/actions-runner/.runner" ]; then
  echo "Runner already registered"
  exit 0
fi
mkdir -p "$HOME/actions-runner" && cd "$HOME/actions-runner"
curl -fsSL -o runner.tar.gz \
  "https://github.com/actions/runner/releases/download/v$3/actions-runner-linux-x64-$3.tar.gz"
tar xzf runner.tar.gz
sudo ./bin/installdependencies.sh
./config.sh --url "https://github.com/$1" --token "$2" --name sandbox-runner --unattended --replace
sudo ./svc.sh install "$USER"
sudo ./svc.sh start
