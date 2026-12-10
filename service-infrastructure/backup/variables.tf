variable "kms_key_arn" {
  type = string
}

variable "external_backup_vaults" {
  description = "List of external account vaults to copy to"
  type = list(object({
    account_id = string
    vault_name = optional(string, "backup_vault")
  }))
  default = []
}

variable "databases_to_backup_arn" {
  type = list(string)
}

variable "backup_frequency" {
  type = string
}

variable "terraform_state_bucket_name" {
  description = "Name of the environment's terraform state S3 bucket to back up."
  type        = string
}

variable "prefix" {
  type = string
}
