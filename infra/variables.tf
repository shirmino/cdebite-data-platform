variable "aws_region" {
  description = "AWS region for CDEBite infrastructure"
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Project prefix for resource naming"
  type        = string
  default     = "cdebite"
}

variable "source_s3_bucket_name" {
  description = "Existing CDEBite S3 source telemetry bucket name"
  type        = string
}

variable "google_service_account_json" {
  description = "Raw JSON string of the cde-sheets-extractor Google Service Account key"
  type        = string
  sensitive   = true
}

variable "databricks_host" {
  description = "Databricks workspace URL"
  type        = string
}

variable "databricks_token" {
  description = "Databricks Personal Access Token (PAT) for dbt/Airflow"
  type        = string
  sensitive   = true
}

variable "gsheet_ids_json" {
  description = "JSON map of the 4 Google Sheet titles to their Spreadsheet IDs"
  type        = string
}