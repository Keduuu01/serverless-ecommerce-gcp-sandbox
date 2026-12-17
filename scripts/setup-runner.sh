#!/usr/bin/env bash
# Run once on the runner VM (Debian 12): installs Docker, Terraform and Python tools
set -euo pipefail
sudo apt-get update
sudo apt-get install -y docker.io git curl gpg python3-venv
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/hashicorp.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com bookworm main" |
  sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
sudo apt-get update
sudo apt-get install -y terraform
sudo usermod -aG docker "$USER"
echo "Tools installed"
