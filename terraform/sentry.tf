provider "sentry" {
  base_url = "https://de.sentry.io/api/"
}

locals {
  sentry_organization = "cantilevr"
  sentry_team         = "cantilevr"
  one_day             = 86400
}

resource "sentry_project" "api" {
  organization = local.sentry_organization
  teams        = [local.sentry_team]
  name         = "lume-api"
  slug         = "lume-api"
  platform     = "java-spring-boot"
  default_key  = false
}

resource "sentry_project" "console" {
  organization = local.sentry_organization
  teams        = [local.sentry_team]
  name         = "lume-console"
  slug         = "lume-console"
  platform     = "javascript-react"
  default_key  = false
}

resource "sentry_key" "api" {
  organization      = local.sentry_organization
  project           = sentry_project.api.slug
  name              = "lume-api"
  rate_limit_window = local.one_day
  rate_limit_count  = 120
}

resource "sentry_key" "console" {
  organization      = local.sentry_organization
  project           = sentry_project.console.slug
  name              = "lume-console"
  rate_limit_window = local.one_day
  rate_limit_count  = 40
}

output "console_sentry_dsn" {
  description = "Console's public DSN, for its build"
  value       = nonsensitive(sentry_key.console.dsn["public"])
}
