#!/usr/bin/env bash
#MISE description="Select a playbook (via gum) and run it"
set -euo pipefail

PB_DIR="playbooks"

PB=$(ls "$PB_DIR/" | gum filter --header "Select a playbook to run") || exit 1
ARGS=$(gum input --placeholder "Extra args (optional), e.g. --check -l web") || exit 1

read -ra extra <<< "$ARGS"
gum confirm "Run playbook?" && ansible-playbook "$PB_DIR/$PB" "${extra[@]}"