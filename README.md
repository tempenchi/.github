# tempenchi/.github

GitHub アカウント `tempenchi` の既定 community health files と共通 GitHub Actions を管理します。

## Repository 設定

個人アカウントの既定 community health files を提供する `.github` repository は public にします。Terraform は `tempenchi/.github` と `tempenchi-reel-ai` を管理します。`.github` は `auto_init = true` で GitHub account の初期 branch 設定に従って README と branch を作ります。branch 名は固定せず、ruleset の `~DEFAULT_BRANCH` が初期化済みの実際の default branch に適用されます。default-branch ruleset は PR を必須にし、branch deletion と force push を禁止します。approval は要求しないため、solo owner も PR 経由で自分の変更を merge できます。

`tempenchi-reel-ai` は既存の `~/tempenchi/reel-ai` の Git 履歴を保つため、2 段階で Terraform 管理を開始します。まず `.github` の Terraform PR で repository entry を追加し、`auto_init = false` と `rulesets = {}` にして merge します。その設定で apply して空の public repository を作成した後、既存 repo から `main` だけを push します。`--all` や `--mirror` は使わず、`dist/`、`node_modules/`、`output/`、cache など Git ignore 対象も push に含めません。main 上で workflow が動き、GitHub Actions checks が成功したことを確認したら、2 回目の Terraform config change を PR で追加します。この変更で active default-branch ruleset を有効化し、merge 後に apply します。required checks は `test`、`yamllint`、`shellcheck`、`Landscape and portrait render smoke (ubuntu-24.04, mise ffmpeg)`、`Playwright E2E (ubuntu-24.04, Chromium)` です。通常の final config は [`terraform/github/locals.tf`](terraform/github/locals.tf) の active ruleset です。

```sh
cd ~/tempenchi/reel-ai
git remote add origin https://github.com/tempenchi/tempenchi-reel-ai.git
git push --set-upstream origin main
```

## Terraform

Terraform は `terraform/modules/repository/` の共通 module を使います。Terraform state は HCP Terraform 復旧までローカルの `terraform/github/terraform.tfstate` に保存し、HCP backend と HCP login は必要ありません。Terraform は state に機密値を含む場合があるため、Git に追加せず、作業端末のファイル権限を制限してください。`.gitignore` は state、backup、workspace state、`.terraform` metadata を除外します。

`.github/workflows/terraform-validation.yml` は Terraform 1.17.3 で fmt/init/validate を実行します。CI は HCP backend を使わず、`contents: read` だけを許可します。ruleset の required check context は job name と同じ `terraform-validate` です。

初回の Terraform apply では repository に自動生成 README しかなく、validation workflow がまだ default branch にありません。初回だけ `locals.tf` の `required_status_checks` を一時的に `[]` にして apply し、PR-only / force-push / deletion protections は有効のままにしてください。workflow を含む repository 内容を feature branch から PR で追加・mergeし、default branch 上で `terraform-validate` が成功してから `required_status_checks = ["terraform-validate"]` に戻して apply します。

`mise run init`、`mise run terra-plan`、`mise run terra-apply` は Terraform を実行する同じ shell で `umask 077` を設定します。各 operation 前に state backup を `$HOME/.local/state/tempenchi-github/` へ作り、copy と内容を検証します。backup に失敗した場合は task を停止し、Terraform を実行しません。初回で state artifacts がまだ無い場合は backup を省略します。GitHub provider は端末環境の `GITHUB_TOKEN` を読み取ります。token は tempenchi の repository 設定に必要な権限だけを持たせ、secret manager から shell に渡してください。token や HCP credentials を Terraform ファイル、`.env`, `*.tfvars`, HCP workspace variables、コマンド引数に保存しないでください。

```sh
umask 077
read -rsp 'GitHub token: ' GITHUB_TOKEN
printf '\n'
export GITHUB_TOKEN
mise run init
mise run terra-plan
```

plan で owner が `tempenchi`、管理対象が `.github` と `tempenchi-reel-ai` のみであること、`.github` の main protection rule が意図どおりであることを確認してから `mise run terra-apply` を実行してください。`tempenchi-reel-ai` の初回作成では `auto_init = false` によって既存の local Git 履歴を保ちます。terraform init を含め、操作前の backup gate を通すため Terraform の operation には mise task を使ってください。作業後は `unset GITHUB_TOKEN` を実行します。

### Local state の保護と backup

State と backup はリポジトリ外へ置き、所有ユーザーだけが読める場所へ backup してください。各 mise task が呼ぶ backup gate は `umask 077` を設定し、state、state backup、workspace state、backend metadata を `$HOME/.local/state/tempenchi-github/` に退避して copy を照合します。HCP へ移行する前には現在の state を最後に操作した Terraform と同じバージョンを使い、すべての Terraform 操作を止めます。

```sh
bash mise/tasks/backup-terraform-state.sh
```

### HCP Terraform 復旧後の state 移行

HCP Terraform 復旧後に専用 organization/workspace を決め、`terraform/github/providers.tf` に HCP cloud backend を設定します。HCP workspace は空の状態で作成し、Execution Mode を `Local` にします。移行元 state の backup を確認し、同じ workspace に他の Terraform 操作がないことを確認してから、各端末で `terraform login` と `mise run init` を実行します。init が local state の移行を尋ねたら、接続先 organization/workspace と移行元 state を照合してから承認します。`terraform state list` と plan で移行後の内容を検証してください。`init -reconfigure` は使いません。

2 台目以降は初回移行済み HCP workspace に接続する前に、その端末の古い local state を helper で backup した後、Terraform が stale state を移行元に選ばないよう元ファイルもリポジトリ外へ移動します。

```sh
set -euo pipefail
umask 077
bash mise/tasks/backup-terraform-state.sh
backup_dir="$HOME/.local/state/tempenchi-github-before-hcp-$(date +%Y%m%d%H%M%S)-$$"
mkdir -p "$backup_dir"
chmod 700 "$backup_dir"
for path in \
  terraform/github/terraform.tfstate \
  terraform/github/terraform.tfstate.backup \
  terraform/github/terraform.tfstate.d \
  terraform/github/.terraform/terraform.tfstate; do
  if [ -e "$path" ]; then
    mv "$path" "$backup_dir/"
  fi
done
```

その後 `terraform login` と `mise run init` を実行します。古い local state を HCP workspace の移行元として選ばないでください。

## Reusable workflows

`sample-reusable-workflows/` の `uses` ref は意図的に無効な `<PIN_40_CHARACTER_COMMIT_SHA>` placeholder です。利用前に `.github` の main に含まれる対象 workflow を確認し、SHA の取得例 `git ls-remote https://github.com/tempenchi/.github.git refs/heads/main` から得た完全な 40 桁 commit SHA に placeholder を置き換えてください。実 repository がまだ作られていない場合は、その最初の commit が push された後に SHA を取得します。新しい workflow version を取り込むときは、新しい SHA を確認して呼び出し側で更新します。

Changesets release と version update caller は `contents: write` と `pull-requests: write` だけを許可します。これらは release branch/tag/commit と PR を作成する fallback `github.token` に必要な範囲で、権限を広げないでください。
