# module を利用してリポジトリを一括管理
module "repository" {
  source   = "../modules/repository"
  for_each = local.repositories

  name             = each.key
  description      = each.value.description
  homepage_url     = try(each.value.homepage_url, "")
  visibility       = try(each.value.visibility, "public")
  has_wiki         = try(each.value.has_wiki, true)
  is_template      = try(each.value.is_template, false)
  auto_init        = try(each.value.auto_init, false)
  allow_auto_merge = try(each.value.allow_auto_merge, false)
  default_branch   = try(each.value.default_branch, null)
  rulesets         = each.value.rulesets
}
