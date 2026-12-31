#!/usr/bin/env bash
#MISE description="Update files from the Go template"
set -euo pipefail

copier update -a .config/.copier-answers.go.yml
