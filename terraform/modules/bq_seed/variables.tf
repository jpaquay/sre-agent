variable "gcp_project_id" {
  description = "Google Cloud Runtime Project ID."
  type        = string
}

variable "logging_project_id" {
  description = "Central Audit & Logging Hub Google Cloud Project ID."
  type        = string
  default     = "your-audit-logging-project-id"
}

variable "gcp_region" {
  description = "Google Cloud region."
  type        = string
  default     = "europe-west1"
}

variable "depends_on_apis" {
  description = "Trigger to wait for BigQuery API enablement."
  type        = any
}
