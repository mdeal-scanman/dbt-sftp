# ---------- Secrets the server reads at boot (SSM Parameter Store) ----------

resource "random_password" "admin" {
  length  = 24
  special = false
}

resource "aws_ssm_parameter" "admin_password" {
  name        = "/${var.name}/admin-password"
  description = "First SFTPGo dashboard admin password (user: admin). Change after first sign-in."
  type        = "SecureString"
  value       = random_password.admin.result
}

resource "aws_ssm_parameter" "oidc_client_secret" {
  name  = "/${var.name}/oidc-client-secret"
  type  = "SecureString"
  value = aws_cognito_user_pool_client.sftpgo.client_secret
}

resource "aws_ssm_parameter" "smtp_password" {
  name  = "/${var.name}/smtp-password"
  type  = "SecureString"
  value = aws_iam_access_key.ses_smtp.ses_smtp_password_v4
}

# ---------- Server ----------

data "aws_ssm_parameter" "ubuntu_arm64" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id"
}

resource "aws_eip" "server" {
  domain = "vpc"
  tags   = { Name = var.name }
}

locals {
  user_data = templatefile("${path.module}/templates/user_data.sh.tftpl", {
    name            = var.name
    region          = var.region
    hostname        = var.hostname
    acme_email      = var.acme_email
    sftpgo_version  = var.sftpgo_version
    log_group       = aws_cloudwatch_log_group.sftpgo.name
    oidc_client_id  = aws_cognito_user_pool_client.sftpgo.id
    oidc_config_url = "https://cognito-idp.${var.region}.amazonaws.com/${aws_cognito_user_pool.main.id}"
    smtp_user       = aws_iam_access_key.ses_smtp.id
    notify_from     = var.notify_from
    files_bucket    = aws_s3_bucket.files.bucket
  })
}

# The boot script only runs on a new server, so a change to any value baked
# into it rebuilds the server. Files are in S3; users come back from a snapshot
# or a dashboard backup (README, "Rebuilding the server").
resource "terraform_data" "boot_settings" {
  input = {
    hostname    = var.hostname
    acme_email  = var.acme_email
    notify_from = var.notify_from
  }
}

resource "aws_instance" "server" {
  ami                    = data.aws_ssm_parameter.ubuntu_arm64.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.server.id]
  iam_instance_profile   = aws_iam_instance_profile.server.name
  user_data              = local.user_data
  monitoring             = false

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb
    encrypted             = true
    delete_on_termination = true # nightly snapshots keep the user database
    tags = {
      Name     = var.name
      Snapshot = "daily"
    }
  }

  tags = { Name = var.name }

  lifecycle {
    # New Ubuntu images should not rebuild a running server. Settings baked into
    # the boot script (hostname, emails, sign-in) rebuild it on purpose, below.
    ignore_changes       = [ami, user_data]
    replace_triggered_by = [terraform_data.boot_settings]
  }

  depends_on = [aws_ssm_parameter.admin_password, aws_ssm_parameter.oidc_client_secret, aws_ssm_parameter.smtp_password]
}

resource "aws_eip_association" "server" {
  instance_id   = aws_instance.server.id
  allocation_id = aws_eip.server.id
}

# ---------- Nightly disk snapshots ----------

data "aws_iam_policy_document" "dlm_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["dlm.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "dlm" {
  name               = "${var.name}-dlm"
  assume_role_policy = data.aws_iam_policy_document.dlm_trust.json
}

resource "aws_iam_role_policy_attachment" "dlm" {
  role       = aws_iam_role.dlm.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}

resource "aws_dlm_lifecycle_policy" "snapshots" {
  description        = "${var.name} nightly snapshots"
  execution_role_arn = aws_iam_role.dlm.arn
  state              = "ENABLED"

  policy_details {
    resource_types = ["VOLUME"]
    target_tags = {
      Project  = "dbt-sftp"
      Snapshot = "daily"
    }

    schedule {
      name = "nightly"
      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["07:00"] # 2 AM US Eastern
      }
      retain_rule {
        count = var.snapshot_retain_count
      }
      copy_tags = true
    }
  }
}
