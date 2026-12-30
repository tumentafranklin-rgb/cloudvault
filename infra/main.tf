terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# The second region is far away, so one disaster cannot hit both
provider "aws" {
  alias  = "recovery"
  region = "us-west-2"
}

resource "aws_kms_key" "main" {
  description         = "Locks the backups in the main region"
  enable_key_rotation = true
}

resource "aws_kms_key" "recovery" {
  provider            = aws.recovery
  description         = "Locks the backups in the recovery region"
  enable_key_rotation = true
}

resource "aws_backup_vault" "main" {
  name        = "cloudvault-main"
  kms_key_arn = aws_kms_key.main.arn
}

resource "aws_backup_vault" "recovery" {
  provider    = aws.recovery
  name        = "cloudvault-recovery"
  kms_key_arn = aws_kms_key.recovery.arn
}

# After 3 days this lock is permanent. Nobody can delete a backup early,
# not even an administrator or someone who stole an administrator's password
resource "aws_backup_vault_lock_configuration" "recovery" {
  provider            = aws.recovery
  backup_vault_name   = aws_backup_vault.recovery.name
  changeable_for_days = 3
  min_retention_days  = 7
  max_retention_days  = 35
}

data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "backup" {
  name               = "cloudvault-backup"
  assume_role_policy = data.aws_iam_policy_document.trust.json
}

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_iam_role_policy_attachment" "restore" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
}

resource "aws_backup_plan" "daily" {
  name = "cloudvault-daily"

  rule {
    rule_name         = "daily-with-second-region"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 5 * * ? *)"

    # Lets a database go back to a chosen minute, not only to the last backup
    enable_continuous_backup = true

    lifecycle {
      delete_after = 35
    }

    copy_action {
      destination_vault_arn = aws_backup_vault.recovery.arn

      lifecycle {
        delete_after = 35
      }
    }
  }
}

# Anything tagged Backup = daily is protected
resource "aws_backup_selection" "tagged" {
  name         = "tagged-resources"
  plan_id      = aws_backup_plan.daily.id
  iam_role_arn = aws_iam_role.backup.arn

  selection_tag {
    type  = "STRINGEQUALS"
    key   = "Backup"
    value = "daily"
  }
}

# Every week AWS restores a database from a recent backup to prove it works
resource "aws_backup_restore_testing_plan" "weekly" {
  name                = "cloudvault_weekly"
  schedule_expression = "cron(0 9 ? * SUN *)"

  recovery_point_selection {
    algorithm             = "LATEST_WITHIN_WINDOW"
    include_vaults        = [aws_backup_vault.main.arn]
    recovery_point_types  = ["CONTINUOUS", "SNAPSHOT"]
    selection_window_days = 7
  }
}

resource "aws_backup_restore_testing_selection" "database" {
  name                      = "cloudvault_database"
  restore_testing_plan_name = aws_backup_restore_testing_plan.weekly.name
  protected_resource_type   = "RDS"
  protected_resource_arns   = ["*"]
  iam_role_arn              = aws_iam_role.backup.arn
}
