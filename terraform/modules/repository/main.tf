terraform {
  required_providers {
    github = {
      source  = "integrations/github"
      version = ">= 6.12.0, < 7.0.0"
    }
  }
}

variable "name" {
  type        = string
  description = "The name of the repository."
}

variable "description" {
  type        = string
  description = "A description of the repository."
  default     = ""
}

variable "homepage_url" {
  type        = string
  description = "The URL of a page related to the repository."
  default     = ""
}

variable "visibility" {
  type        = string
  description = "The visibility of the repository. Can be 'public' or 'private'."
  default     = "public"

  validation {
    condition     = contains(["public", "private"], var.visibility)
    error_message = "visibility must be 'public' or 'private'."
  }
}

variable "has_wiki" {
  type        = bool
  description = "Whether the repository has wiki enabled."
  default     = true
}

variable "is_template" {
  type        = bool
  description = "Whether the repository is available as a template repository."
  default     = false
}

variable "auto_init" {
  type        = bool
  description = "Whether to initialize the repository with an initial commit."
  default     = false
}

variable "allow_auto_merge" {
  type        = bool
  description = "Whether to allow auto-merge for pull requests. Only effective for public repositories on GitHub Free."
  default     = false
}

variable "default_branch" {
  type        = string
  description = "Optional default branch override; null keeps the branch created during repository initialization."
  default     = null
}

variable "rulesets" {
  type = map(object({
    target           = string
    enforcement      = string
    include_refs     = list(string)
    exclude_refs     = list(string)
    deletion         = bool
    non_fast_forward = bool
    pull_request = optional(object({
      required_approving_review_count   = number
      required_review_thread_resolution = bool
      dismiss_stale_reviews_on_push     = bool
    }), null)
    required_status_checks = list(string)
    bypass_actors = optional(list(object({
      actor_id    = number
      actor_type  = string
      bypass_mode = string
    })), [])
  }))
  description = "A map of rulesets to apply to the repository."
  default     = {}
}

variable "actions_secrets" {
  type        = map(string)
  description = "A map of secrets to set for GitHub Actions."
  default     = {}
  sensitive   = true
}

variable "dependabot_secrets" {
  type        = map(string)
  description = "A map of secrets to set for Dependabot."
  default     = {}
  sensitive   = true
}

variable "integration_id" {
  type        = number
  description = "The integration ID for GitHub Actions or other apps."
  default     = 15368
}

locals {
  default_branch_ref = var.default_branch == null ? "" : "refs/heads/${var.default_branch}"

  # 既定ブランチを実際に保護している ruleset の required_status_checks だけを集める。
  # enforcement が disabled のもの、branch 以外を対象にするもの、既定ブランチを
  # 含まない/除外しているものは auto-merge の待機対象にならないため数えない。
  active_default_branch_checks = flatten([
    for r in var.rulesets : r.required_status_checks
    if r.target == "branch"
    && r.enforcement == "active"
    && (contains(r.include_refs, "~DEFAULT_BRANCH") || contains(r.include_refs, local.default_branch_ref))
    && !contains(r.exclude_refs, "~DEFAULT_BRANCH")
    && !contains(r.exclude_refs, local.default_branch_ref)
  ])
}

resource "github_repository" "repo" {
  name                   = var.name
  description            = var.description
  homepage_url           = var.homepage_url
  visibility             = var.visibility
  delete_branch_on_merge = true
  allow_update_branch    = true
  allow_auto_merge       = var.allow_auto_merge
  auto_init              = var.auto_init
  has_issues             = true
  has_projects           = true
  has_wiki               = var.has_wiki
  is_template            = var.is_template

  # 個人リポジトリでは allow_forking の変更が API エラーになるため無視する
  # template から派生作成された repo を初回 import する際、template ブロックを
  # 削除する PATCH に副作用で allow_forking が同梱されエラーになるため、
  # template も ignore_changes に含める。脆弱性アラートは専用 resource で管理し、
  # github_repository の旧属性による差分は無視する。
  lifecycle {
    ignore_changes = [
      allow_forking,
      template,
      vulnerability_alerts,
      ignore_vulnerability_alerts_during_read,
    ]

    precondition {
      condition     = !(var.allow_auto_merge && var.visibility == "private")
      error_message = "allow_auto_merge は GitHub Free の private リポジトリでは API に無視され、Terraform が恒久 diff になります。public リポジトリにのみ指定してください。"
    }

    precondition {
      condition     = !var.allow_auto_merge || length(local.active_default_branch_checks) > 0
      error_message = "allow_auto_merge を有効にするには、既定ブランチを保護する active な branch ruleset に required_status_checks が 1 つ以上必要です。待機対象が無いと auto-merge は即時マージと同義になります。"
    }
  }
}

resource "github_repository_vulnerability_alerts" "this" {
  repository = github_repository.repo.name
  enabled    = true
}

resource "github_repository_dependabot_security_updates" "this" {
  repository = github_repository.repo.name
  enabled    = true

  depends_on = [github_repository_vulnerability_alerts.this]
}

resource "github_branch_default" "default" {
  count      = var.default_branch == null ? 0 : 1
  repository = github_repository.repo.name
  branch     = var.default_branch
}

resource "github_repository_ruleset" "this" {
  for_each    = var.rulesets
  name        = each.key
  repository  = github_repository.repo.name
  target      = each.value.target
  enforcement = each.value.enforcement

  # Explicit default branch overrides must be applied before rules target ~DEFAULT_BRANCH.
  depends_on = [github_branch_default.default]

  conditions {
    ref_name {
      include = each.value.include_refs
      exclude = each.value.exclude_refs
    }
  }

  dynamic "bypass_actors" {
    for_each = each.value.bypass_actors
    content {
      actor_id    = bypass_actors.value.actor_id
      actor_type  = bypass_actors.value.actor_type
      bypass_mode = bypass_actors.value.bypass_mode
    }
  }

  rules {
    deletion         = each.value.deletion
    non_fast_forward = each.value.non_fast_forward

    dynamic "pull_request" {
      for_each = each.value.pull_request != null ? [each.value.pull_request] : []
      content {
        required_approving_review_count   = pull_request.value.required_approving_review_count
        dismiss_stale_reviews_on_push     = pull_request.value.dismiss_stale_reviews_on_push
        required_review_thread_resolution = pull_request.value.required_review_thread_resolution
      }
    }

    dynamic "required_status_checks" {
      for_each = length(each.value.required_status_checks) > 0 ? [1] : []
      content {
        strict_required_status_checks_policy = false
        dynamic "required_check" {
          for_each = each.value.required_status_checks
          content {
            context        = required_check.value
            integration_id = var.integration_id
          }
        }
      }
    }
  }
}

resource "github_actions_secret" "this" {
  for_each        = nonsensitive(toset(keys(var.actions_secrets)))
  repository      = github_repository.repo.name
  secret_name     = each.key
  plaintext_value = var.actions_secrets[each.key]

  # GitHub does not expose existing secret plaintext, so never overwrite it
  # during adoption or later plans. New secrets still receive their initial value.
  lifecycle {
    ignore_changes = [plaintext_value]
  }
}

resource "github_dependabot_secret" "this" {
  for_each        = nonsensitive(toset(keys(var.dependabot_secrets)))
  repository      = github_repository.repo.name
  secret_name     = each.key
  plaintext_value = var.dependabot_secrets[each.key]

  # GitHub does not expose existing secret plaintext, so never overwrite it
  # during adoption or later plans. New secrets still receive their initial value.
  lifecycle {
    ignore_changes = [plaintext_value]
  }
}
