output "server_ip" {
  description = "Fixed IP address. At Wix, add an A record: sftp -> this address."
  value       = aws_eip.server.public_ip
}

output "wix_dns_records" {
  description = "Records to add at Wix (Domains > Manage DNS Records)."
  value = concat(
    [{ type = "A", host = split(".", var.hostname)[0], value = aws_eip.server.public_ip }],
    [for t in aws_ses_domain_dkim.mail.dkim_tokens : {
      type  = "CNAME"
      host  = "${t}._domainkey"
      value = "${t}.dkim.amazonses.com"
    }],
  )
}

output "files_bucket" {
  description = "S3 bucket SFTPGo users and groups point at (filesystem: S3, region us-east-1, no keys)."
  value       = aws_s3_bucket.files.bucket
}

output "audit_bucket" {
  value = aws_s3_bucket.audit.bucket
}

output "dashboard_url" {
  value = "https://${var.hostname}/web/admin"
}

output "admin_password_parameter" {
  description = "SSM parameter holding the first admin password (user: admin)."
  value       = aws_ssm_parameter.admin_password.name
}

output "sso_redirect_urls" {
  description = "Redirect URLs to enter in the Microsoft Entra and Google app registrations."
  value = {
    cognito_domain = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${var.region}.amazoncognito.com"
    microsoft      = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${var.region}.amazoncognito.com/oauth2/idpresponse"
    google         = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${var.region}.amazoncognito.com/oauth2/idpresponse"
  }
}

output "server_instance_id" {
  description = "Open a shell on the server: AWS console > Systems Manager > Session Manager."
  value       = aws_instance.server.id
}
