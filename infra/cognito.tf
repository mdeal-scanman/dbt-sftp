# Single sign-on: one Cognito sign-in page offering Microsoft and Google.
# SFTPGo trusts Cognito; Cognito trusts Microsoft and Google.
# A provider is added only once its client ID is set (see README, step 5).

locals {
  google_enabled    = var.google_client_id != ""
  microsoft_enabled = var.microsoft_client_id != "" && var.microsoft_tenant_id != ""

  sso_providers = concat(
    local.google_enabled ? ["Google"] : [],
    local.microsoft_enabled ? ["Microsoft"] : [],
  )
}

resource "aws_cognito_user_pool" "main" {
  name                     = var.name
  deletion_protection      = "ACTIVE"
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  # Nobody signs up on their own; access comes only through Microsoft or Google,
  # and SFTPGo still requires a matching login created by DBT staff.
  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length    = 14
    require_lowercase = true
    require_uppercase = true
    require_numbers   = true
    require_symbols   = false
  }
}

resource "aws_cognito_user_pool_domain" "main" {
  domain       = "${var.name}-${substr(local.account_id, -6, 6)}"
  user_pool_id = aws_cognito_user_pool.main.id
}

resource "aws_cognito_identity_provider" "google" {
  count         = local.google_enabled ? 1 : 0
  user_pool_id  = aws_cognito_user_pool.main.id
  provider_name = "Google"
  provider_type = "Google"

  provider_details = {
    client_id        = var.google_client_id
    client_secret    = var.google_client_secret
    authorize_scopes = "openid email profile"
  }

  attribute_mapping = {
    email    = "email"
    username = "sub"
  }
}

resource "aws_cognito_identity_provider" "microsoft" {
  count         = local.microsoft_enabled ? 1 : 0
  user_pool_id  = aws_cognito_user_pool.main.id
  provider_name = "Microsoft"
  provider_type = "OIDC"

  provider_details = {
    client_id                 = var.microsoft_client_id
    client_secret             = var.microsoft_client_secret
    oidc_issuer               = "https://login.microsoftonline.com/${var.microsoft_tenant_id}/v2.0"
    authorize_scopes          = "openid email profile"
    attributes_request_method = "GET"
  }

  attribute_mapping = {
    email    = "email"
    username = "sub"
  }
}

resource "aws_cognito_user_pool_client" "sftpgo" {
  name                                 = "sftpgo"
  user_pool_id                         = aws_cognito_user_pool.main.id
  generate_secret                      = true
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  callback_urls                        = ["https://${var.hostname}/web/oidc/redirect"]
  logout_urls                          = ["https://${var.hostname}/"]
  supported_identity_providers         = length(local.sso_providers) > 0 ? local.sso_providers : ["COGNITO"]

  depends_on = [aws_cognito_identity_provider.google, aws_cognito_identity_provider.microsoft]
}
