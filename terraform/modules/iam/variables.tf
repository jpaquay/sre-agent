variable "gcp_project_id" {
  description = "Google Cloud Project ID."
  type        = string
}

variable "logging_project_id" {
  description = "Central Audit & Logging Hub Google Cloud Project ID."
  type        = string
  default     = "your-audit-logging-project-id"
}

variable "pam_approver_principals" {
  description = "List of IAM principals authorized to approve PAM gke-editor JIT grants."
  type        = list(string)
  default     = ["group:gcp-security-admins@example.com"]
}

variable "telemetry_bucket_name" {
  description = "Name of the GCS telemetry bucket for scoped reporter write access."
  type        = string
  default     = ""
}

variable "depends_on_apis" {
  description = "API enablement dependency trigger."
  type        = string
}
