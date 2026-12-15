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

resource "sentry_project" "cellar" {
  organization       = local.sentry_organization
  teams              = [local.sentry_team]
  name               = "lume-cellar"
  slug               = "lume-cellar"
  platform           = "javascript-nextjs"
  default_key        = false
  default_rules      = false
  scrub_ip_addresses = true
}

resource "sentry_key" "api" {
  organization      = local.sentry_organization
  project           = sentry_project.api.slug
  name              = "lume-api"
  rate_limit_window = local.one_day
  rate_limit_count  = 100
}

resource "sentry_key" "console" {
  organization      = local.sentry_organization
  project           = sentry_project.console.slug
  name              = "lume-console"
  rate_limit_window = local.one_day
  rate_limit_count  = 40
}

resource "sentry_key" "cellar" {
  organization      = local.sentry_organization
  project           = sentry_project.cellar.slug
  name              = "lume-cellar"
  rate_limit_window = local.one_day
  rate_limit_count  = 20
}

output "console_sentry_dsn" {
  description = "Console's public DSN, for its build"
  value       = nonsensitive(sentry_key.console.dsn["public"])
}

locals {
  sentry_projects = {
    api     = sentry_project.api.slug
    console = sentry_project.console.slug
    cellar  = sentry_project.cellar.slug
  }

  # Sentry's default alerts on lume-api and Console, imported; lume-cellar's has none.
  sentry_imported_alerts = {
    api     = "1549899"
    console = "1549900"
  }
}

data "sentry_project_error_monitor" "projects" {
  for_each     = local.sentry_projects
  organization = local.sentry_organization
  project      = each.value

  # The project's slug is known at plan, so without this it's read before lume-cellar's project exists.
  depends_on = [sentry_project.cellar]
}

import {
  for_each = local.sentry_imported_alerts
  to       = sentry_alert.new_error[each.key]
  id       = "${local.sentry_organization}/${each.value}"
}

resource "sentry_alert" "new_error" {
  for_each          = local.sentry_projects
  organization      = local.sentry_organization
  name              = "A new error in ${each.value}"
  monitor_ids       = [data.sentry_project_error_monitor.projects[each.key].id]
  frequency_minutes = 0

  trigger_conditions = [
    { first_seen_event = {} },
  ]

  action_filters = [
    {
      logic_type = "any-short"
      conditions = []
      actions = [
        {
          email = {
            target_type      = "issue_owners"
            fallthrough_type = "ActiveMembers"
          }
        },
      ]
    },
  ]
}
