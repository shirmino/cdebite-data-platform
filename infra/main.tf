terraform {
  required_version = ">= 1.5.0"

  backend "s3" {
    bucket       = "cdebite-terraform-state-uche-eu-central-1"
    key          = "prod/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true # Native S3 state locking (Terraform >= 1.10)
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "CDEBite-Data-Platform"
      Environment = "prod"
      ManagedBy   = "Terraform"
    }
  }
}

# ------------------------------------------------------------------------------
# 1. S3 Raw Data Lake Bucket (Landing Zone for Parquet Files)
# ------------------------------------------------------------------------------
resource "aws_s3_bucket" "raw_lake" {
  bucket        = "${var.project_name}-raw-data-lake-uche-${var.aws_region}"
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "raw_lake_versioning" {
  bucket = aws_s3_bucket.raw_lake.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "raw_lake_sse" {
  bucket = aws_s3_bucket.raw_lake.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "raw_lake_pab" {
  bucket                  = aws_s3_bucket.raw_lake.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ------------------------------------------------------------------------------
# 2. AWS SSM Parameter Store (Pipeline Secrets & Configs)
#    Note: Supabase DB credentials are already stored in SSM by the client.
# ------------------------------------------------------------------------------
resource "aws_ssm_parameter" "google_sa_json" {
  name        = "/${var.project_name}/prod/google/service_account_json"
  description = "Google Service Account JSON key for extracting the 4 tracker sheets"
  type        = "SecureString"
  value       = var.google_service_account_json

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "gsheet_ids" {
  name        = "/${var.project_name}/prod/google/spreadsheet_ids"
  description = "JSON mapping of CDEBite operational tracker Google Sheet IDs"
  type        = "String"
  value       = var.gsheet_ids_json
}

resource "aws_ssm_parameter" "raw_bucket_name" {
  name        = "/${var.project_name}/prod/s3/raw_lake_bucket"
  description = "Target S3 Raw Data Lake bucket name"
  type        = "String"
  value       = aws_s3_bucket.raw_lake.id
}

resource "aws_ssm_parameter" "source_bucket_name" {
  name        = "/${var.project_name}/prod/s3/source_telemetry_bucket"
  description = "Source S3 telemetry bucket name"
  type        = "String"
  value       = var.source_s3_bucket_name
}

resource "aws_ssm_parameter" "databricks_host" {
  name        = "/${var.project_name}/prod/databricks/host"
  description = "Databricks workspace URL"
  type        = "String"
  value       = var.databricks_host
}

resource "aws_ssm_parameter" "databricks_token" {
  name        = "/${var.project_name}/prod/databricks/token"
  description = "Databricks Personal Access Token"
  type        = "SecureString"
  value       = var.databricks_token

  lifecycle {
    ignore_changes = [value]
  }
}
