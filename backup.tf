resource "aws_backup_vault" "fiscal_vault" {
  name        = "accounting-fiscal-vault"
  kms_key_arn = aws_kms_key.fiscal_kms.arn
}

resource "aws_backup_plan" "fiscal_plan" {
  name = "accounting-daily-7yr-retention"

  rule {
    rule_name         = "daily-snapshot-7yr"
    target_vault_name = aws_backup_vault.fiscal_vault.name
    schedule          = "cron(0 3 * * ? *)"

    lifecycle {
      cold_storage_after = 90
      delete_after       = 2555 # Retenção de 7 anos
    }
  }
}

resource "aws_iam_role" "backup_role" {
  name = "accounting-aws-backup-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "backup_policy" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
  role       = aws_iam_role.backup_role.name
}

resource "aws_backup_selection" "fiscal_selection" {
  iam_role_arn = aws_iam_role.backup_role.arn
  name         = "quickbooks-and-ebs-selection"
  plan_id      = aws_backup_plan.fiscal_plan.id

  selection_tag {
    type  = "STRINGEQUALS"
    key   = "Backup"
    value = "Daily-7Years"
  }
}
