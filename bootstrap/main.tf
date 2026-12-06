# One-time setup, run once by hand from AWS CloudShell (see README).
# Creates the Terraform state bucket and the IAM role GitHub Actions uses
# to deploy, so no AWS access keys are ever stored in GitHub.

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = {
      Project   = "dbt-sftp"
      ManagedBy = "terraform-bootstrap"
    }
  }
}

variable "github_repo" {
  description = "GitHub repository allowed to deploy, as owner/name."
  type        = string
  default     = "mdeal-scanman/dbt-sftp"
}

variable "github_repo_with_ids" {
  description = "Same repository as owner@ownerID/name@repoID, as it appears in GitHub's sign-in token."
  type        = string
  default     = "mdeal-scanman@365230867/dbt-sftp@1484791492"
}

data "aws_caller_identity" "current" {}

locals {
  state_bucket = "dbt-sftp-tfstate-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket" "state" {
  bucket = local.state_bucket
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# GitHub Actions sign-in to AWS (OpenID Connect, short-lived credentials).
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]
}

data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      # GitHub now puts the owner and repository IDs in the subject
      # (repo:owner@ID/name@ID:...); the plain form is kept for older tokens.
      values = [
        "repo:${var.github_repo}:*",
        "repo:${var.github_repo_with_ids}:*",
      ]
    }
  }
}

resource "aws_iam_role" "deploy" {
  name                 = "dbt-sftp-github-deploy"
  assume_role_policy   = data.aws_iam_policy_document.github_trust.json
  max_session_duration = 3600
}

# Broad rights are needed to create the stack (VPC, EC2, IAM roles, S3, KMS,
# Cognito, SES, CloudWatch). Narrow this once the stack is stable.
resource "aws_iam_role_policy_attachment" "deploy_admin" {
  role       = aws_iam_role.deploy.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

output "state_bucket" {
  value = aws_s3_bucket.state.bucket
}

output "deploy_role_arn" {
  description = "Put this in the GitHub repository variable AWS_DEPLOY_ROLE_ARN."
  value       = aws_iam_role.deploy.arn
}
