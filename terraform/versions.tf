terraform {
  required_version = "~> 1.17"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.29"
    }
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.109"
    }
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.71"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.5"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
    sentry = {
      source  = "jianyuan/sentry"
      version = "~> 0.17"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.4"
    }
  }

  backend "s3" {
    bucket = "lume-terraform-state"
    key    = "terraform.tfstate"
    region = "auto"
    endpoints = {
      s3 = "https://eb8ff1aa6ee6b3d8f491b09af22e8f6c.eu.r2.cloudflarestorage.com"
    }
    use_path_style              = true
    use_lockfile                = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}
