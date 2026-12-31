module "ci_role" {
  source        = "./access"
  ci_account_id = var.ci_account_id
}

module "parameters" {
  source = "./parameter_store"
  parameters = {
    "PROTOTYPES_PASSWORD" : {
      type  = "SecureString"
      value = var.parameters["PROTOTYPES_PASSWORD"]
    }
    EPB_TEAM_MAIN_SLACK_URL : {
      type  = "SecureString"
      value = var.parameters["EPB_TEAM_MAIN_SLACK_URL"]
    }
  }
}

module "secrets" {
  source = "./secrets"

  secrets = {
    "SCOTLAND_BUCKET_NAME" : module.scotland_data.bucket_name
    "SCOTLAND_BUCKET_ACCESS_KEY" : module.scotland_data.s3_access_key
    "SCOTLAND_BUCKET_SECRET" : module.scotland_data.s3_secret
    "SCOTLAND_BUCKET_READONLY_ACCESS_KEY" : module.scotland_data.s3_readonly_access_key
    "SCOTLAND_BUCKET_READONLY_SECRET" : module.scotland_data.s3_readonly_secret
  }
}

module "prototypes" {
  source     = "./prototypes"
  ci_role_id = module.ci_role.ci_role_id
  environment_variables = {
    "PASSWORD" : module.parameters.parameter_arns["PROTOTYPES_PASSWORD"],
  }
  domain_name     = var.domain_name
  waf_acl_arn     = module.waf.waf_acl_arn
  waf_alb_acl_arn = module.waf_alb.waf_acl_arn
  logs_bucket_url = module.logging.logs_bucket_url
}

module "tech_docs" {
  source                 = "./tech-docs"
  ci_account_id          = var.ci_account_id
  ci_role_id             = module.ci_role.ci_role_id
  login_credentials_hash = base64encode("${var.tech_docs_credentials.username}:${var.tech_docs_credentials.password}")
  domain_name            = var.domain_name
  waf_acl_arn            = module.waf.waf_acl_arn
  logs_bucket_url        = module.logging.logs_bucket_url
}

module "api_docs" {
  source          = "./api-docs"
  ci_account_id   = var.ci_account_id
  domain_name     = var.domain_name
  ci_role_id      = module.ci_role.ci_role_id
  waf_acl_arn     = module.waf.waf_acl_arn
  logs_bucket_url = module.logging.logs_bucket_url
}

module "logging" {
  source = "./logging"
  region = var.region
}

module "alerts" {
  source = "./alerts"

  region                    = var.region
  environment               = "developer"
  main_slack_webhook_url    = var.parameters["EPB_TEAM_MAIN_SLACK_URL"]
  cloudtrail_log_group_name = module.logging.cloudtrail_log_group_name
}

module "scotland_data" {
  source      = "./s3_bucket_data_export"
  bucket_name = "scotland-data"
  allow_write = true
}

module "backup_kms_key" {
  source     = "./kms"
  account_id = var.integration_account_id
}

module "backup_vault" {
  source      = "./backup"
  kms_key_arn = module.backup_kms_key.key_arn
  account_id  = var.integration_account_id
}

# This being on us-east-1 is a requirement for CloudFront to use the WAF
module "waf" {
  source = "./waf"
  providers = {
    aws = aws.us-east
  }
  prefix = "developer"
}

module "waf_alb" {
  source = "./waf_alb"
  prefix = "developer"
}
