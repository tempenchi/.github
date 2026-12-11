#!/bin/bash

#MISE description="terraform applyを実行する"
#MISE shell="bash -c"
#MISE quiet=false
set -euo pipefail
umask 077

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
source "${SCRIPT_DIR}/../common.sh"

bash "${SCRIPT_DIR}/backup-terraform-state.sh"

if ! terraform -chdir=terraform/github apply; then
  log_red "terraform apply の実行に失敗しました。"
  exit 1
fi
