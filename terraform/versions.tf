terraform {
  required_version = "~> 1.17"

  # Credentials come from AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY: the R2 token's keys.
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
