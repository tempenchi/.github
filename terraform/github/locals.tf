locals {
  # このアカウントで Terraform が管理する repository。
  repositories = {
    ".github" = {
      description      = "Default community health files for tempenchi repositories"
      visibility       = "public"
      has_wiki         = false
      auto_init        = true
      allow_auto_merge = true
      rulesets = {
        "default-branch-protection" = {
          target           = "branch"
          enforcement      = "active"
          include_refs     = ["~DEFAULT_BRANCH"]
          exclude_refs     = []
          deletion         = true
          non_fast_forward = true
          pull_request = {
            required_approving_review_count   = 0
            dismiss_stale_reviews_on_push     = true
            required_review_thread_resolution = true
          }
          # 初回 bootstrap apply 後に required check を有効化。
          required_status_checks = ["terraform-validate"]
        }
      }
    }
    "tempenchi-reel-ai" = {
      description      = "Reel-AI video editing and rendering toolkit"
      visibility       = "public"
      has_wiki         = false
      auto_init        = false
      allow_auto_merge = true
      rulesets = {
        "default-branch-protection" = {
          target           = "branch"
          enforcement      = "active"
          include_refs     = ["~DEFAULT_BRANCH"]
          exclude_refs     = []
          deletion         = true
          non_fast_forward = true
          pull_request = {
            required_approving_review_count   = 0
            dismiss_stale_reviews_on_push     = true
            required_review_thread_resolution = true
          }
          required_status_checks = [
            "test",
            "yamllint",
            "shellcheck",
            "Landscape and portrait render smoke (ubuntu-24.04, mise ffmpeg)",
            "Playwright E2E (ubuntu-24.04, Chromium)",
          ]
        }
      }
    }
  }
}
