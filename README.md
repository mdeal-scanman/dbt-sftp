# DBT SFTP site

Replacement for Files.com: **SFTPGo Community edition** on one EC2 server, files in **Amazon S3**,
sign-in with passwords, SSH keys, or Microsoft 365 / Google single sign-on.
Design and migration plan: https://claude.ai/artifact/Vag6cS5BFaZaEWzmpS3QWE

Region `us-east-1`. Hostname `sftp.dealbusinesstech.com` (DNS at Wix). About $45/month.

## What gets built

| Part | What it is |
| --- | --- |
| `bootstrap/` | One-time: Terraform state bucket and the role GitHub uses to deploy (no AWS keys in GitHub) |
| `infra/network.tf` | Own VPC, one public subnet, firewall open on 22 (SFTP), 443 (dashboard), 80 (certificate checks) |
| `infra/storage.tf` | Encrypted files bucket (DBT KMS key, 30-day undo of deletes), locked audit-log bucket |
| `infra/server.tf` | t4g.medium Ubuntu 24.04 server with fixed IP, nightly disk snapshots (14 kept) |
| `infra/templates/user_data.sh.tftpl` | First-boot setup: SFTPGo, automatic security updates, HTTPS certificate, log shipping |
| `infra/monitoring.tf` | Activity logs (1 year), audit copy, email alarms, automatic recovery and reboot |
| `infra/cognito.tf` | One sign-in page with Microsoft and Google buttons |
| `infra/ses.tf` | Notification email from @dealbusinesstech.com |

No admin SSH: open a shell from the AWS console under **Systems Manager > Session Manager**.

## First-time setup (about 30 minutes, once)

1. **Bootstrap AWS** (AWS console, region N. Virginia, open **CloudShell**):
   upload `bootstrap/main.tf` with **Actions > Upload file**, then run
   ```bash
   mkdir -p ~/bootstrap && mv ~/main.tf ~/bootstrap/ && cd ~/bootstrap
   curl -sSLo tf.zip "https://releases.hashicorp.com/terraform/1.10.5/terraform_1.10.5_linux_$( [ "$(uname -m)" = aarch64 ] && echo arm64 || echo amd64 ).zip"
   unzip -oq tf.zip terraform && ./terraform init && ./terraform apply
   ```
   Note the two outputs: `state_bucket` and `deploy_role_arn`. (Done 2026-12-06 in account 021913935667.)

2. **GitHub settings** (repository > Settings > Secrets and variables > Actions > Variables):

   | Variable | Value |
   | --- | --- |
   | `AWS_DEPLOY_ROLE_ARN` | `deploy_role_arn` from step 1 |
   | `TF_STATE_BUCKET` | `state_bucket` from step 1 |
   | `ALERT_EMAIL` | Where alarms go |
   | `ACME_EMAIL` | Contact for the HTTPS certificate |

3. **Deploy**: merge the pull request (or Actions > terraform > Run workflow). The job log ends
   with the DNS records to add at Wix. Confirm the alarm-subscription email AWS sends.

4. **Wix DNS** (Domains > Manage DNS Records): add the A record `sftp` and the three DKIM CNAMEs
   from the output. Within about 10 minutes of the A record working, the server gets its HTTPS
   certificate and the dashboard opens at `https://sftp.dealbusinesstech.com/web/admin`.
   First admin user is `admin`; its password is in Systems Manager > Parameter Store >
   `/dbt-sftp/admin-password`. Change it and turn on two-factor at first sign-in.

5. **Email**: in the SES console, request production access (removes the sandbox limit of
   sending only to verified addresses). Usually approved within a day.

6. **Single sign-on** (can wait until after the first tests):
   - Microsoft: Entra admin center > App registrations > New. Redirect URI = the `microsoft`
     value from `terraform output sso_redirect_urls`. Create a client secret.
   - Google: Google Cloud console > APIs & Services > Credentials > OAuth client ID (Web).
     Redirect URI = the `google` value from the same output.
   - Put the IDs in GitHub variables `MICROSOFT_TENANT_ID`, `MICROSOFT_CLIENT_ID`,
     `GOOGLE_CLIENT_ID` and the secrets in GitHub secrets `MICROSOFT_CLIENT_SECRET`,
     `GOOGLE_CLIENT_SECRET`, then re-run the workflow.
   - Only Cognito changes; the server needs no rebuild.

## Setting up customers in the dashboard

Create one **group** per customer:

- Filesystem: **AWS S3**, bucket = `terraform output files_bucket`, region `us-east-1`,
  leave access key and secret **empty** (the server's role is used),
  key prefix `customers/<customer>/`.
- Permissions per folder, e.g. `/inbound` upload only, `/outbound` download only.

Then create each login as a member of the group. For single sign-on, the SFTPGo username must be
the person's Microsoft or Google email address.

Notifications, inbox (upload-only share link) and reports are set up under
**Event Manager** and **Shares** in the dashboard.

## Day to day

- Change infrastructure: edit `infra/`, open a pull request, read the plan in the Actions log, merge.
- Users, groups, shares, notifications: SFTPGo dashboard, no code change needed.
- Security updates install automatically; the server may reboot at 3 AM Eastern when needed.

## Rebuilding the server

Files live in S3 and are never on the server. The SFTPGo user database lives on the server
disk, which is snapshotted nightly (14 kept). Changing the hostname, `ACME_EMAIL` or the
notification sender rebuilds the server, so before that, export users from the dashboard
(Maintenance > Backup) and restore them on the new server, or restore from a snapshot.

## Known items to check on the first test deploy

- SFTPGo log path and the failed-login alarm wording (add once real log lines are seen).
- Microsoft sign-in for customers from **other** Microsoft 365 tenants: the Cognito Microsoft
  provider trusts DBT's tenant. Guest invites or a per-customer provider may be needed.
