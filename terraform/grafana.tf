provider "grafana" {}

locals {
  grafana_stack = "vividcow650"
}

data "grafana_cloud_stack" "lume" {
  slug = local.grafana_stack
}

resource "grafana_cloud_access_policy" "alloy" {
  region       = data.grafana_cloud_stack.lume.region_slug
  name         = "lume-alloy"
  display_name = "lume-alloy"
  scopes       = ["metrics:write", "logs:write", "traces:write"]

  realm {
    type       = "stack"
    identifier = data.grafana_cloud_stack.lume.id
  }
}

resource "grafana_cloud_access_policy_token" "alloy" {
  region           = data.grafana_cloud_stack.lume.region_slug
  access_policy_id = grafana_cloud_access_policy.alloy.policy_id
  name             = "lume-alloy"
  display_name     = "lume-alloy"
}
