variable "resend_dkim" {
  description = "The DKIM TXT record's value on resend._domainkey.lumeserve.com, from Resend's domain page"
  type        = string
}

variable "resend_send" {
  description = "The CNAME record's target on send.lumeserve.com, from Resend's domain page"
  type        = string
}

variable "resend_rsend" {
  description = "The CNAME record's target on rsend.lumeserve.com, from Resend's domain page"
  type        = string
}

variable "packages_read_token" {
  description = "A GitHub token with read:packages, for Console's Pages build to install @cantilevr packages"
  type        = string
  sensitive   = true
}

variable "admin_ssh_public_key" {
  description = "The public key allowed to SSH into the Hetzner server as root, once port 22 is opened"
  type        = string
}

variable "alert_email" {
  description = "Where alerts that aren't urgent are emailed, the GitHub Actions secret ALERT_EMAIL"
  type        = string
  sensitive   = true
}

variable "argocd_email" {
  description = "The only address Cloudflare Access lets into Argo CD's UI, the GitHub Actions secret ARGOCD_EMAIL"
  type        = string
  sensitive   = true
}
