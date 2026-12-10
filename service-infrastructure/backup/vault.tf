resource "aws_backup_vault" "this" {
  name        = "${var.prefix}-backup-vault"
  kms_key_arn = var.kms_key_arn
}

data "aws_iam_policy_document" "this" {
  statement {
    effect = "Allow"

    principals {
      type = "AWS"
      identifiers = [
        for vault in var.external_backup_vaults :
        "arn:aws:iam::${vault.account_id}:root"
      ]
    }

    actions = [
      "backup:CopyIntoBackupVault"
    ]

    resources = [aws_backup_vault.this.arn]
  }
}

resource "aws_backup_vault_policy" "this" {
  backup_vault_name = aws_backup_vault.this.name
  policy            = data.aws_iam_policy_document.this.json
}

resource "aws_backup_plan" "this" {
  name = "${var.prefix}-register-backup-plan"

  rule {
    rule_name         = "${var.prefix}-register-backup-rule"
    target_vault_name = aws_backup_vault.this.name
    schedule          = var.backup_frequency

    lifecycle {
      delete_after = 14
    }

    dynamic "copy_action" {
      for_each = var.external_backup_vaults

      content {
        destination_vault_arn = "arn:aws:backup:eu-west-2:${copy_action.value.account_id}:backup-vault:${copy_action.value.vault_name}"

        lifecycle {
          delete_after = 14
        }
      }
    }
  }
}

resource "aws_backup_selection" "this" {
  iam_role_arn = aws_iam_role.this.arn
  name         = "resource_assignment"
  plan_id      = aws_backup_plan.this.id

  resources = var.databases_to_backup_arn
}

resource "aws_backup_plan" "terraform_state" {
  count = var.terraform_state_bucket_name != null ? 1 : 0
  name  = "${var.prefix}-terraform-state-backup-plan"

  rule {
    rule_name         = "${var.prefix}-terraform-state-backup-rule"
    target_vault_name = aws_backup_vault.this.name
    schedule          = var.backup_frequency

    lifecycle {
      delete_after = 14
    }

    copy_action {
      destination_vault_arn = "arn:aws:backup:eu-west-2:${var.backup_account_id}:backup-vault:${var.backup_account_vault_name}"
      lifecycle {
        delete_after = 14
      }
    }
  }
}

resource "aws_backup_selection" "terraform_state" {
  count        = var.terraform_state_bucket_name != null ? 1 : 0
  iam_role_arn = aws_iam_role.this.arn
  name         = "terraform_state_resource_assignment"
  plan_id      = aws_backup_plan.terraform_state[0].id

  resources = ["arn:aws:s3:::${var.terraform_state_bucket_name}"]
}

resource "aws_iam_role" "this" {
  name               = "${var.prefix}-aws-backup-service-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
}

data "aws_iam_policy_document" "assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "attach-backup-policy" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_iam_role_policy_attachment" "attach-restore-policy" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
}

resource "aws_iam_role_policy_attachment" "attach-s3-backup-policy" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForS3Backup"
}

resource "aws_iam_role_policy_attachment" "attach-s3-restore-policy" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForS3Restore"
}
