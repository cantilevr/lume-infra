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
