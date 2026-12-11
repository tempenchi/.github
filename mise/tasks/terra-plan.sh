#!/bin/bash

#MISE description="terraform planを実行する"
#MISE shell="bash -c"
#MISE quiet=false
set -euo pipefail
umask 077

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
source "${SCRIPT_DIR}/../common.sh"

bash "${SCRIPT_DIR}/backup-terraform-state.sh"

if ! terraform -chdir=terraform/github plan; then
  log_red "terraform plan の実行に失敗しました。"
  exit 1
fi
