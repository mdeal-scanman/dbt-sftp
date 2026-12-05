# Notification emails (upload alerts, share links, password resets) sent through Amazon SES
# from @dealbusinesstech.com. The DKIM records in the outputs must be added at Wix.

resource "aws_ses_domain_identity" "mail" {
  domain = var.mail_domain
}

resource "aws_ses_domain_dkim" "mail" {
  domain = aws_ses_domain_identity.mail.domain
}

# SES SMTP login for SFTPGo. It can only send email from the verified domain.
resource "aws_iam_user" "ses_smtp" {
  name = "${var.name}-ses-smtp"
}

resource "aws_iam_user_policy" "ses_smtp" {
  name = "send-from-domain"
  user = aws_iam_user.ses_smtp.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ses:SendRawEmail", "ses:SendEmail"]
      Resource = aws_ses_domain_identity.mail.arn
    }]
  })
}

resource "aws_iam_access_key" "ses_smtp" {
  user = aws_iam_user.ses_smtp.name
}
