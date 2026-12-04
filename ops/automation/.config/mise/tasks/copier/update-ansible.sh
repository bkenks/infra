#!/usr/bin/env bash
#MISE description="Update files from the Ansible template"
set -euo pipefail

copier update -a .config/.copier-answers.ansible.yml