variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Prefix for resource names."
  type        = string
  default     = "dbt-sftp"
}

variable "hostname" {
  description = "Public hostname customers connect to. DNS is managed at Wix."
  type        = string
  default     = "sftp.dealbusinesstech.com"
}

variable "mail_domain" {
  description = "Domain notification emails are sent from."
  type        = string
  default     = "dealbusinesstech.com"
}

variable "notify_from" {
  description = "From address for notification emails."
  type        = string
  default     = "sftp@dealbusinesstech.com"
}

variable "alert_email" {
  description = "Where server alarms (down, disk full, failed logins) are emailed. Set in GitHub variable ALERT_EMAIL."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "Must be a single email address, for example you@dealbusinesstech.com."
  }
}

variable "acme_email" {
  description = "Contact email for the Let's Encrypt certificate."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.acme_email))
    error_message = "Must be a single email address, for example you@dealbusinesstech.com."
  }
}

variable "instance_type" {
  description = "EC2 size for the SFTPGo server."
  type        = string
  default     = "t4g.medium"
}

variable "root_volume_gb" {
  description = "Server disk size. Files live in S3, so this only holds the OS, SFTPGo and its database."
  type        = number
  default     = 30
}

variable "sftpgo_version" {
  description = "SFTPGo package version to install from the official Ubuntu PPA. Empty = latest."
  type        = string
  default     = ""
}

variable "admin_cidrs" {
  description = "Extra IP ranges allowed to reach the dashboard. Empty = open to all (logins still required)."
  type        = list(string)
  default     = []
}

variable "noncurrent_version_days" {
  description = "Days to keep old versions of overwritten or deleted files."
  type        = number
  default     = 30
}

variable "log_retention_days" {
  description = "Days to keep activity logs in CloudWatch."
  type        = number
  default     = 365
}

variable "audit_retention_days" {
  description = "Days the locked audit copy cannot be deleted. No compliance rule applies, so 1 year by default."
  type        = number
  default     = 365
}

variable "snapshot_retain_count" {
  description = "Nightly disk snapshots to keep."
  type        = number
  default     = 14
}

# Single sign-on. Leave the IDs empty to skip a provider until its app registration exists.
variable "google_client_id" {
  type    = string
  default = ""
}

variable "google_client_secret" {
  type      = string
  default   = ""
  sensitive = true
}

variable "microsoft_tenant_id" {
  description = "Microsoft Entra tenant ID of the DBT Microsoft 365 tenant."
  type        = string
  default     = ""
}

variable "microsoft_client_id" {
  type    = string
  default = ""
}

variable "microsoft_client_secret" {
  type      = string
  default   = ""
  sensitive = true
}
