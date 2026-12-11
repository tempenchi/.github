---
name: terraform-operations
description: このリポジトリの Terraform 設定・state の調査や変更、init/plan/apply/import、HCP Terraform への state 移行を行うときに使います。local state の保護と README の移行手順に従ってください。
---

# Terraform Operations

## Current local state

- HCP Terraform は一時停止中です。現在は local backend を使い、HCP organization/workspace や `terraform login` を要求しません。
- State は `terraform/github/terraform.tfstate` に作られます。作業前に `umask 077` を設定し、state、backup、`.terraform` metadata を Git に追加しません。
- HCP 復旧前の通常操作は `mise run init`、`mise run terra-plan`、`mise run terra-apply` を使います。各 task は Terraform operation の前に fail-closed state backup helper を実行します。GitHub provider token は端末の `GITHUB_TOKEN` から渡し、source code や `.tfvars` に保存しません。
- plan に意図しない大規模 create/destroy があれば止めて原因を調査します。apply 時は同じ apply 実行が表示する plan を確認し、先に行った plan と同一とはみなしません。

## HCP state migration after service restoration

- 初回移行と追加端末の接続手順は [README.md の HCP Terraform 手順](../../../README.md) を正本として実行します。HCP organization/workspace を推測したり、通常手順を短縮したりしません。
- 移行元 state を最後に操作した Terraform CLI と同じバージョンを使います。すべての Terraform 操作を止め、README の手順で state、backup、workspace state、backend metadata を権限を限定した場所に退避してください。
- 移行先 workspace が空で、接続先 organization/workspace が正しいことを確認してから通常の `terraform init` で local state を移します。state lock や移行確認を迂回せず、`init -reconfigure` や手動 state 編集は行いません。
- 追加端末では stale な local state を移行元にしないよう、README に従い state と metadata を退避してから remote workspace に接続します。

## Import blocks

`terraform/github/imports.tf` は、既存の外部 resource を Terraform state に取り込む場合にだけ変更します。`locals.tf` の変更に連動して import block を追加しません。
