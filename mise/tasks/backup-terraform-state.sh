#!/usr/bin/env bash

set -euo pipefail
umask 077

state_paths=(
  terraform/github/terraform.tfstate
  terraform/github/terraform.tfstate.backup
  terraform/github/terraform.tfstate.d
  terraform/github/.terraform/terraform.tfstate
)
existing_paths=()
for path in "${state_paths[@]}"; do
  if [[ -e "$path" ]]; then
    existing_paths+=("$path")
  fi
done

if [[ -e terraform/github/terraform.tfstate.backup && ! -f terraform/github/terraform.tfstate ]]; then
  printf 'Terraform state backup exists but the current default-workspace state is missing; stop and inspect state files.\n' >&2
  exit 1
fi

if ((${#existing_paths[@]} == 0)); then
  exit 0
fi

backup_root="$HOME/.local/state/tempenchi-github"
mkdir -p "$backup_root"
chmod 700 "$backup_root"
backup_dir=$(mktemp -d "$backup_root/backup.XXXXXX")

for path in "${existing_paths[@]}"; do
  mkdir -p "$backup_dir/$(dirname "$path")"
  if ! cp -R -p "$path" "$backup_dir/$path"; then
    printf 'Failed to back up Terraform state artifact: %s\n' "$path" >&2
    exit 1
  fi
  if [[ -d "$path" ]]; then
    if ! diff -qr "$path" "$backup_dir/$path" >/dev/null; then
      printf 'Terraform state backup verification failed: %s\n' "$path" >&2
      exit 1
    fi
  elif ! cmp -s "$path" "$backup_dir/$path"; then
    printf 'Terraform state backup verification failed: %s\n' "$path" >&2
    exit 1
  fi
done

printf 'Terraform state backup verified: %s\n' "$backup_dir"
