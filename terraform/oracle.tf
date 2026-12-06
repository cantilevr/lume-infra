provider "oci" {
  tenancy_ocid = local.tenancy_ocid
  user_ocid    = "ocid1.user.oc1..aaaaaaaakvzhczzafpym2s2arxgyc43t45qjapux76m274rvybylvhaygi5q"
  fingerprint  = "8c:d8:78:e2:77:8e:be:59:91:7a:85:5b:3a:ce:7c:1e"
  private_key  = var.oci_private_key
  region       = "eu-frankfurt-1"
}

locals {
  tenancy_ocid       = "ocid1.tenancy.oc1..aaaaaaaaybgz52l6znsorkdflr7xa22d3vnkvpal26bbctgutivnr2r7rfla"
  kubernetes_version = "v1.37.1"
  node_image         = "Oracle-Linux-9.8-aarch64-2026.10.16-0-OKE-1.37.1-2067"

  vcn_cidr      = "10.0.0.0/16"
  endpoint_cidr = "10.0.0.0/28"
  node_cidr     = "10.0.10.0/24"
}

resource "oci_identity_compartment" "lume" {
  compartment_id = local.tenancy_ocid
  name           = "lume"
  description    = "lume's resources"
  enable_delete  = true
}

locals {
  compartment_id = oci_identity_compartment.lume.id
}

data "oci_identity_availability_domains" "all" {
  compartment_id = local.tenancy_ocid
}

data "oci_core_services" "all" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

locals {
  oracle_services = data.oci_core_services.all.services[0]
}

resource "oci_core_vcn" "lume" {
  compartment_id = local.compartment_id
  display_name   = "lume-vcn"
  cidr_blocks    = [local.vcn_cidr]
  dns_label      = "lume"
}

resource "oci_core_internet_gateway" "lume" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.lume.id
  display_name   = "lume-internet-gateway"
}

resource "oci_core_nat_gateway" "lume" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.lume.id
  display_name   = "lume-nat-gateway"
}

resource "oci_core_service_gateway" "lume" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.lume.id
  display_name   = "lume-service-gateway"

  services {
    service_id = local.oracle_services.id
  }
}

resource "oci_core_route_table" "public" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.lume.id
  display_name   = "lume-public"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.lume.id
  }
}

resource "oci_core_route_table" "private" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.lume.id
  display_name   = "lume-private"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.lume.id
  }

  route_rules {
    destination       = local.oracle_services.cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.lume.id
  }
}

resource "oci_core_security_list" "endpoint" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.lume.id
  display_name   = "lume-endpoint"

  ingress_security_rules {
    description = "The Kubernetes API, from anywhere"
    protocol    = "6"
    source      = "0.0.0.0/0"

    tcp_options {
      min = 6443
      max = 6443
    }
  }

  ingress_security_rules {
    description = "The nodes, to the control plane"
    protocol    = "6"
    source      = local.node_cidr

    tcp_options {
      min = 12250
      max = 12250
    }
  }

  ingress_security_rules {
    description = "Path MTU discovery, from the nodes"
    protocol    = "1"
    source      = local.node_cidr

    icmp_options {
      type = 3
      code = 4
    }
  }

  egress_security_rules {
    description      = "Oracle's services"
    protocol         = "6"
    destination      = local.oracle_services.cidr_block
    destination_type = "SERVICE_CIDR_BLOCK"

    tcp_options {
      min = 443
      max = 443
    }
  }

  egress_security_rules {
    description = "The control plane, to the nodes"
    protocol    = "all"
    destination = local.node_cidr
  }
}

resource "oci_core_security_list" "nodes" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.lume.id
  display_name   = "lume-nodes"

  ingress_security_rules {
    description = "Only the VCN"
    protocol    = "all"
    source      = local.vcn_cidr
  }

  ingress_security_rules {
    description = "Path MTU discovery, for traffic through the NAT gateway"
    protocol    = "1"
    source      = "0.0.0.0/0"

    icmp_options {
      type = 3
      code = 4
    }
  }

  egress_security_rules {
    description = "Anywhere, through the NAT and service gateways"
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
}

resource "oci_core_subnet" "endpoint" {
  compartment_id    = local.compartment_id
  vcn_id            = oci_core_vcn.lume.id
  display_name      = "lume-endpoint"
  cidr_block        = local.endpoint_cidr
  dns_label         = "endpoint"
  route_table_id    = oci_core_route_table.public.id
  security_list_ids = [oci_core_security_list.endpoint.id]
}

resource "oci_core_subnet" "nodes" {
  compartment_id             = local.compartment_id
  vcn_id                     = oci_core_vcn.lume.id
  display_name               = "lume-nodes"
  cidr_block                 = local.node_cidr
  dns_label                  = "nodes"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.private.id
  security_list_ids          = [oci_core_security_list.nodes.id]
}

resource "oci_containerengine_cluster" "lume" {
  compartment_id     = local.compartment_id
  name               = "lume-cluster"
  type               = "BASIC_CLUSTER"
  kubernetes_version = local.kubernetes_version
  vcn_id             = oci_core_vcn.lume.id

  cluster_pod_network_options {
    cni_type = "FLANNEL_OVERLAY"
  }

  endpoint_config {
    is_public_ip_enabled = true
    subnet_id            = oci_core_subnet.endpoint.id
  }

  options {
    kubernetes_network_config {
      pods_cidr     = "10.244.0.0/16"
      services_cidr = "10.96.0.0/16"
    }
  }
}

data "oci_containerengine_node_pool_option" "arm64" {
  node_pool_option_id   = "all"
  compartment_id        = local.tenancy_ocid
  node_pool_k8s_version = local.kubernetes_version
  node_pool_os_arch     = "AARCH64"
}

locals {
  node_image_id = one([
    for source in data.oci_containerengine_node_pool_option.arm64.sources :
    source.image_id if source.source_name == local.node_image
  ])
}

resource "oci_containerengine_node_pool" "lume" {
  cluster_id         = oci_containerengine_cluster.lume.id
  compartment_id     = local.compartment_id
  name               = "lume-pool"
  kubernetes_version = local.kubernetes_version
  node_shape         = "VM.Standard.A1.Flex"

  node_shape_config {
    ocpus         = 2
    memory_in_gbs = 12
  }

  node_source_details {
    source_type             = "IMAGE"
    image_id                = local.node_image_id
    boot_volume_size_in_gbs = 50
  }

  node_config_details {
    size = 1

    dynamic "placement_configs" {
      for_each = data.oci_identity_availability_domains.all.availability_domains

      content {
        availability_domain = placement_configs.value.name
        subnet_id           = oci_core_subnet.nodes.id
      }
    }

    node_pool_pod_network_option_details {
      cni_type = "FLANNEL_OVERLAY"
    }
  }

  lifecycle {
    precondition {
      condition     = local.node_image_id != null
      error_message = "OKE no longer offers the image ${local.node_image} for ${local.kubernetes_version}: pin one it offers."
    }
  }
}

resource "oci_budget_budget" "tenancy" {
  compartment_id = local.tenancy_ocid
  display_name   = "lume-budget"
  description    = "The whole tenancy's spend, which the Always Free allowance keeps at zero"
  amount         = 1
  reset_period   = "MONTHLY"
  target_type    = "COMPARTMENT"
  targets        = [local.tenancy_ocid]
}

resource "oci_budget_alert_rule" "spend" {
  budget_id      = oci_budget_budget.tenancy.id
  display_name   = "lume-spend"
  type           = "ACTUAL"
  threshold      = 100
  threshold_type = "PERCENTAGE"
  recipients     = var.alert_email
  message        = "Oracle Cloud is charging for something: the tenancy's spend this month is above its 1 euro budget."
}
