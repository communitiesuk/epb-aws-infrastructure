locals {
  db_subnet           = var.environment == "stag" ? module.networking.private_subnet_group_name : module.networking.private_db_subnet_group_name
  dwh_security_groups = [module.warehouse_application.ecs_security_group_id, module.bastion.security_group_id, module.warehouse_scheduled_tasks_application.ecs_security_group_id, module.warehouse_api_application.ecs_security_group_id, module.data_warehouse_glue[0].glue_security_group_id]
  data_service_url    = replace(var.data_service_url, ".digital", "")
  terraform_state_bucket_name_list = {
    intg = "epbr-integration-terraform-state"
    stag = "epbr-staging-terraform-state"
    prod = "epbr-production-terraform-state"
  }
}

module "account_security" {
  source = "./account_security"
}

module "networking" {
  source         = "./networking"
  prefix         = local.prefix
  region         = var.region
  vpc_cidr_block = var.vpc_cidr_block
}

module "access" {
  source        = "./access"
  ci_account_id = var.ci_account_id
  environment   = var.environment
}

module "ssl_certificate" {
  source                    = "./ssl"
  domain_name               = var.domain_name
  subject_alternative_names = var.subject_alternative_names
}

# This being on us-east-1 is a requirement for CloudFront to use the SSL certificate
module "cdn_certificate" {
  source = "./ssl"
  providers = {
    aws = aws.us-east
  }
  domain_name               = var.domain_name
  subject_alternative_names = var.subject_alternative_names
}

module "ssl_certificate_epb_data" {
  source                    = "./ssl"
  domain_name               = local.data_service_url
  subject_alternative_names = [local.data_service_url, var.data_service_url, "api.${local.data_service_url}"]
}

module "cdn_certificate_epb_data" {
  source = "./ssl"
  providers = {
    aws = aws.us-east
  }
  domain_name               = local.data_service_url
  subject_alternative_names = [local.data_service_url, var.data_service_url, "api.${local.data_service_url}"]
}

# This being on us-east-1 is a requirement for CloudFront to use the WAF
module "waf" {
  source = "./waf"
  providers = {
    aws = aws.us-east
  }
  environment              = var.environment
  prefix                   = local.prefix
  forbidden_ip_addresses   = [for ip in var.banned_ip_addresses : ip["ip_address"]]
  forbidden_ipv6_addresses = [for ip in var.banned_ipv6_addresses : ip["ip_address"]]
  allowed_ip_addresses     = [for ip in var.permitted_ip_addresses : ip["ip_address"]]
  allowed_ipv6_addresses   = [for ip in var.permitted_ipv6_addresses : ip["ip_address"]]
}

module "waf_alb" {
  source = "./waf_alb"
  prefix = local.prefix
}

module "onelogin_keys" {
  source = "./tls_key"
  count  = 1
}


resource "random_string" "epb_data_frontend_session_secret" {
  length  = 64
  special = false

  lifecycle {
    prevent_destroy = true
  }
}

module "secrets" {
  source = "./secrets"
  secrets = {
    "EPB_API_URL" : "https://${module.register_api_application.internal_alb_name}.${var.domain_name}:443"
    "EPB_AUTH_SERVER" : "https://${module.auth_application.internal_alb_name}.${var.domain_name}:443/auth"
    "EPB_DATA_FRONTEND_DELIVERY_SNS_ARN" : module.data_frontend_delivery[0].sns_topic_arn
    "EPB_DATA_FRONTEND_SESSION_SECRET" : random_string.epb_data_frontend_session_secret.result
    "EPB_DATA_WAREHOUSE_API_URL" : "https://${module.warehouse_api_application.internal_alb_name}.${var.domain_name}"
    "EPB_DATA_WAREHOUSE_QUEUES_URI" : module.warehouse_redis.redis_uri
    "EPB_UNLEASH_URI" : "https://${module.toggles_application.internal_alb_name}.${var.domain_name}:443/api"
    "EPB_QUEUES_URI" : module.warehouse_redis.redis_uri
    "EPB_ADDRESSING_URL" : "https://${module.addressing_application[0].internal_alb_name}.${var.domain_name}"
    "ONELOGIN_CLIENT_ID" : var.parameters["ONELOGIN_CLIENT_ID"]
    "ONELOGIN_HOST_URL" : var.parameters["ONELOGIN_HOST_URL"]
    "ONELOGIN_TLS_KEYS" : jsonencode({ "kid" = module.onelogin_keys[0].key_id, "private_key" = module.onelogin_keys[0].private_key_pem, "public_key" = module.onelogin_keys[0].public_key_pem })
    "LANDMARK_DATA_BUCKET_NAME" : module.landmark_data.bucket_name
    "ODE_BUCKET_NAME" : module.open_data_export.bucket_name
    "ODE_BUCKET_ACCESS_KEY" : module.open_data_export.s3_access_key
    "ODE_BUCKET_SECRET" : module.open_data_export.s3_secret
    "ONS_POSTCODE_BUCKET_NAME" : module.ons_postcode_data.bucket_name
    "RDS_API_V2_SERVICE_CONNECTION_STRING" : module.register_api_database_v2.rds_db_connection_string
    "RDS_API_V2_SERVICE_READER_CONNECTION_STRING" : module.register_api_database_v2.rds_db_reader_connection_string
    "RDS_API_V2_SERVICE_PASSWORD" : module.register_api_database_v2.rds_db_password
    "RDS_API_V2_SERVICE_USERNAME" : module.register_api_database_v2.rds_db_username
    "RDS_AUTH_V2_SERVICE_CONNECTION_STRING" : module.auth_database_v2.rds_db_connection_string
    "RDS_AUTH_V2_SERVICE_PASSWORD" : module.auth_database_v2.rds_db_password
    "RDS_AUTH_V2_SERVICE_USERNAME" : module.auth_database_v2.rds_db_username
    "RDS_TOGGLES_V2_CONNECTION_STRING" : module.toggles_database_v2.rds_db_connection_string
    "RDS_TOGGLES_V2_PASSWORD" : module.toggles_database_v2.rds_db_password
    "RDS_TOGGLES_V2_USERNAME" : module.toggles_database_v2.rds_db_username
    "RDS_WAREHOUSE_V2_CONNECTION_STRING" : module.warehouse_database_v2.rds_db_connection_string
    "RDS_WAREHOUSE_V2_READER_CONNECTION_STRING" : module.warehouse_database_v2.rds_db_reader_connection_string
    "RDS_WAREHOUSE_V2_PASSWORD" : module.warehouse_database_v2.rds_db_password
    "RDS_WAREHOUSE_V2_USERNAME" : module.warehouse_database_v2.rds_db_username
    "RDS_ADDRESSING_CONNECTION_STRING" : module.addressing_database[0].rds_db_connection_string
    "RDS_ADDRESSING_READER_CONNECTION_STRING" : module.addressing_database[0].rds_db_reader_connection_string
    "RDS_ADDRESSING_PASSWORD" : module.addressing_database[0].rds_db_password
    "RDS_ADDRESSING_USERNAME" : module.addressing_database[0].rds_db_username
    "UD_BUCKET_NAME" : module.user_data.bucket_name
    "WAREHOUSE_EXPORT_BUCKET_NAME" : module.warehouse_document_export.bucket_name
    "WAREHOUSE_EXPORT_BUCKET_ACCESS_KEY" : module.warehouse_document_export.s3_access_key
    "WAREHOUSE_EXPORT_BUCKET_SECRET" : module.warehouse_document_export.s3_secret
  }
}

module "parameter_store" {
  source = "./parameter_store"
  parameters = {
    "APP_ENV" : {
      type  = "String"
      value = var.parameters["APP_ENV"]
    }
    DOMESTIC_APPROVED_SOFTWARE : {
      type  = "String"
      value = var.parameters["DOMESTIC_APPROVED_SOFTWARE"]
    }
    EPB_API_DOCS_URL : {
      type  = "String"
      value = lookup(var.parameters, "EPB_API_DOCS_URL", "https://api-docs.epcregisters.net")
    }
    EPB_TEAM_SLACK_URL : {
      type  = "SecureString"
      value = var.parameters["EPB_TEAM_SLACK_URL"]
    }
    EPB_TEAM_MAIN_SLACK_URL : {
      type  = "SecureString"
      value = var.parameters["EPB_TEAM_MAIN_SLACK_URL"]
    }
    "EPB_UNLEASH_AUTH_TOKEN" : {
      type  = "SecureString"
      value = var.parameters["EPB_UNLEASH_AUTH_TOKEN"]
    }
    "FRONTEND_EPB_AUTH_CLIENT_ID" : {
      type  = "SecureString"
      value = var.parameters["FRONTEND_EPB_AUTH_CLIENT_ID"]
    }
    "FRONTEND_EPB_AUTH_CLIENT_SECRET" : {
      type  = "SecureString"
      value = var.parameters["FRONTEND_EPB_AUTH_CLIENT_SECRET"]
    }
    "REGISTER_API_EPB_AUTH_CLIENT_ID" : {
      type  = "SecureString"
      value = var.parameters["REGISTER_API_EPB_AUTH_CLIENT_ID"]
    }
    "REGISTER_API_EPB_AUTH_CLIENT_SECRET" : {
      type  = "SecureString"
      value = var.parameters["REGISTER_API_EPB_AUTH_CLIENT_SECRET"]
    }
    "JWT_ISSUER" : {
      type  = "SecureString"
      value = var.parameters["JWT_ISSUER"]
    }
    "JWT_SECRET" : {
      type  = "SecureString"
      value = var.parameters["JWT_SECRET"]
    }
    "LANG" : {
      type  = "String"
      value = var.parameters["LANG"]
    }
    "LOGSTASH_HOST" : {
      type  = "SecureString"
      value = var.parameters["LOGSTASH_HOST"]
    }
    "LOGSTASH_PORT" : {
      type  = "SecureString"
      value = var.parameters["LOGSTASH_PORT"]
    }
    "OPEN_DATA_REPORT_TYPE" : {
      type  = "String"
      value = var.parameters["OPEN_DATA_REPORT_TYPE"]
    }
    "OS_DATA_HUB_API_KEY" : {
      type  = "SecureString"
      value = var.parameters["OS_DATA_HUB_API_KEY"]
    }
    NON_DOMESTIC_APPROVED_SOFTWARE : {
      type  = "String"
      value = var.parameters["NON_DOMESTIC_APPROVED_SOFTWARE"]
      tier  = "Advanced"
    }
    "NOTIFY_CLIENT_API_KEY" : {
      type  = "SecureString"
      value = var.parameters["NOTIFY_CLIENT_API_KEY"]
    }
    "NOTIFY_EMAIL_RECIPIENT" : {
      type  = "SecureString"
      value = var.parameters["NOTIFY_EMAIL_RECIPIENT"]
    }
    "NOTIFY_TEMPLATE_ID" : {
      type  = "String"
      value = var.parameters["NOTIFY_TEMPLATE_ID"]
    }
    "NOTIFY_OPT_OUT_TEMPLATE_ID" : {
      type  = "String"
      value = var.parameters["NOTIFY_OPT_OUT_TEMPLATE_ID"]
    }
    "NOTIFY_OPT_OUT_EMAIL_RECIPIENT" : {
      type  = "SecureString"
      value = var.parameters["NOTIFY_OPT_OUT_EMAIL_RECIPIENT"]
    }
    "NOTIFY_DATA_API_KEY" : {
      type  = "SecureString"
      value = var.parameters["NOTIFY_DATA_API_KEY"]
    }
    "NOTIFY_DATA_DOWNLOAD_TEMPLATE_ID" : {
      type  = "String"
      value = var.parameters["NOTIFY_DATA_TEMPLATE_ID"]
    }
    "NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID" : {
      type  = "String"
      value = var.parameters["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
    }
    "RACK_ENV" : {
      type  = "String"
      value = var.parameters["RACK_ENV"]
    }
    "RAILS_ENV" : {
      type  = "String"
      value = var.parameters["RAILS_ENV"]
    }
    "SENTRY_DSN_AUTH_SERVER" : {
      type  = "SecureString"
      value = var.parameters["SENTRY_DSN_AUTH_SERVER"]
    }
    "SENTRY_DSN_DATA_WAREHOUSE" : {
      type  = "SecureString"
      value = var.parameters["SENTRY_DSN_DATA_WAREHOUSE"]
    }
    "SENTRY_DSN_REGISTER_API" : {
      type  = "SecureString"
      value = var.parameters["SENTRY_DSN_REGISTER_API"]
    }
    "SENTRY_DSN_REGISTER_WORKER" : {
      type  = "SecureString"
      value = var.parameters["SENTRY_DSN_REGISTER_WORKER"]
    }
    "SENTRY_DSN_FRONTEND" : {
      type  = "SecureString"
      value = var.parameters["SENTRY_DSN_FRONTEND"]
    }
    "SENTRY_DSN_DATA_FRONTEND" : {
      type  = "SecureString"
      value = var.parameters["SENTRY_DSN_DATA_FRONTEND"]
    }
    "SENTRY_DSN_ADDRESSING" : {
      type  = "SecureString"
      value = var.parameters["SENTRY_DSN_ADDRESSING"]
    }
    "SLACK_EPB_BOT_TOKEN" : {
      type  = "SecureString"
      value = var.parameters["SLACK_EPB_BOT_TOKEN"]
    }
    "STAGE" : {
      type  = "String"
      value = var.parameters["STAGE"]
    }
    "STATIC_START_PAGE_FINDING_EN" : {
      type  = "String"
      value = var.parameters["STATIC_START_PAGE_FINDING_EN"]
    }
    "STATIC_START_PAGE_FINDING_CY" : {
      type  = "String"
      value = var.parameters["STATIC_START_PAGE_FINDING_CY"]
    }
    "STATIC_START_PAGE_GETTING_EN" : {
      type  = "String"
      value = var.parameters["STATIC_START_PAGE_GETTING_EN"]
    }
    "STATIC_START_PAGE_GETTING_CY" : {
      type  = "String"
      value = var.parameters["STATIC_START_PAGE_GETTING_CY"]
    }
    "TOGGLES_SECRET" : {
      type  = "SecureString"
      value = var.parameters["TOGGLES_SECRET"]
    }
    "URL_PREFIX" : {
      type  = "String"
      value = var.parameters["URL_PREFIX"]
    }
    "VALID_DOMESTIC_SCHEMAS" : {
      type  = "String"
      value = var.parameters["VALID_DOMESTIC_SCHEMAS"]
    }
    "VALID_NON_DOMESTIC_SCHEMAS" : {
      type  = "String"
      value = var.parameters["VALID_NON_DOMESTIC_SCHEMAS"]
    }
    "WAREHOUSE_EPB_AUTH_CLIENT_ID" : {
      type  = "SecureString"
      value = var.parameters["WAREHOUSE_EPB_AUTH_CLIENT_ID"]
    }
    "WAREHOUSE_EPB_AUTH_CLIENT_SECRET" : {
      type  = "SecureString"
      value = var.parameters["WAREHOUSE_EPB_AUTH_CLIENT_SECRET"]
    }
  }
}

# applications and backing services—

module "toggles_database_v2" {
  source = "./rds"

  db_name                  = "unleash"
  instance_class           = var.environment == "intg" ? "db.t3.micro" : "db.m5.large"
  prefix                   = "${local.prefix}-toggles"
  postgres_version         = var.postgres_versions["toggles"]
  security_group_ids       = [module.toggles_application.ecs_security_group_id, module.bastion.security_group_id]
  storage_backup_period    = 1
  storage_size             = 5
  subnet_group_name        = local.db_subnet
  vpc_id                   = module.networking.vpc_id
  multi_az                 = var.environment == "prod" ? true : false
  name_suffix              = "v2"
  kms_key_id               = module.rds_kms_key.key_arn
  rds_parameter_group_name = "unleash"
}

module "toggles_application" {
  source                = "./application"
  ci_account_id         = var.ci_account_id
  prefix                = "${local.prefix}-toggles"
  region                = var.region
  container_port        = 4242
  egress_ports          = [80, 443, 5432, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {}
  secrets = {
    "DATABASE_URL" : module.secrets.secret_arns["RDS_TOGGLES_V2_CONNECTION_STRING"],
  }
  parameters                    = module.parameter_store.parameter_arns
  parameter_filter              = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  vpc_id                        = module.networking.vpc_id
  fluentbit_ecr_url             = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn          = module.fluentbit_config.config_arn
  fluentbit_bucket_arn          = module.fluentbit_config.bucket_arn
  private_subnet_ids            = module.networking.private_subnet_ids
  health_check_path             = "/health"
  aws_cloudwatch_log_group_id   = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name = module.logging.cloudwatch_log_group_name
  logs_bucket_name              = module.logging.logs_bucket_name
  logs_bucket_url               = module.logging.logs_bucket_url
  internal_alb_config = {
    ssl_certificate_arn = module.ssl_certificate.certificate_arn
  }
  front_door_config = {
    ssl_certificate_arn          = module.ssl_certificate.certificate_arn
    cdn_certificate_arn          = module.cdn_certificate.certificate_arn
    cdn_allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cdn_cached_methods           = ["GET", "HEAD", "OPTIONS"]
    cdn_cache_ttl                = 0
    cdn_aliases                  = toset(["toggles.${var.domain_name}"])
    waf_acl_arn                  = module.waf.waf_acl_arn
    waf_alb_acl_arn              = module.waf_alb.waf_acl_arn
    public_subnet_ids            = module.networking.public_subnet_ids
    path_based_routing_overrides = []
    extra_lb_target_groups       = 0
  }
  fargate_weighting         = var.environment == "prod" ? { standard : 10, spot : 0 } : { standard : 0, spot : 10 }
  has_target_tracking       = false
  cloudwatch_ecs_events_arn = module.logging.cloudwatch_ecs_events_arn
}

module "auth_application" {
  source                             = "./application"
  ci_account_id                      = var.ci_account_id
  deployment_minimum_healthy_percent = var.environment == "intg" ? 0 : 100
  prefix                             = "${local.prefix}-auth"
  region                             = var.region
  container_port                     = 3001
  egress_ports                       = [80, 443, 5432, var.parameters["LOGSTASH_PORT"]]
  environment_variables              = {}
  secrets = {
    "DATABASE_URL" : module.secrets.secret_arns["RDS_AUTH_V2_SERVICE_CONNECTION_STRING"],
    "EPB_UNLEASH_URI" : module.secrets.secret_arns["EPB_UNLEASH_URI"]
  }
  parameters = merge(module.parameter_store.parameter_arns, {
    "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_AUTH_SERVER"]
  })
  parameter_filter              = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  has_exec_cmd_task             = true
  vpc_id                        = module.networking.vpc_id
  fluentbit_ecr_url             = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn          = module.fluentbit_config.config_arn
  fluentbit_bucket_arn          = module.fluentbit_config.bucket_arn
  private_subnet_ids            = module.networking.private_subnet_ids
  health_check_path             = "/auth/healthcheck"
  aws_cloudwatch_log_group_id   = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name = module.logging.cloudwatch_log_group_name
  logs_bucket_name              = module.logging.logs_bucket_name
  logs_bucket_url               = module.logging.logs_bucket_url
  internal_alb_config = {
    ssl_certificate_arn = module.ssl_certificate.certificate_arn
  }
  front_door_config = {
    ssl_certificate_arn          = module.ssl_certificate.certificate_arn
    cdn_certificate_arn          = module.cdn_certificate.certificate_arn
    cdn_allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cdn_cached_methods           = ["GET", "HEAD", "OPTIONS"]
    cdn_cache_ttl                = 0
    cdn_aliases                  = toset(["auth.${var.domain_name}"])
    waf_acl_arn                  = module.waf.waf_acl_arn
    waf_alb_acl_arn              = module.waf_alb.waf_acl_arn
    public_subnet_ids            = module.networking.public_subnet_ids
    path_based_routing_overrides = []
    extra_lb_target_groups       = 1
  }
  fargate_weighting                = var.environment == "prod" ? { standard : 10, spot : 0 } : { standard : 0, spot : 10 }
  has_target_tracking              = false
  cloudwatch_ecs_events_arn        = module.logging.cloudwatch_ecs_events_arn
  is_fluentbit_container_essential = var.environment == "intg" ? true : false
}

module "auth_database_v2" {
  source = "./rds"

  db_name                  = "epb"
  instance_class           = var.environment == "intg" ? "db.t3.micro" : "db.m5.large"
  postgres_version         = var.postgres_versions["auth"]
  prefix                   = "${local.prefix}-auth"
  security_group_ids       = [module.auth_application.ecs_security_group_id, module.bastion.security_group_id]
  storage_backup_period    = 1 # to prevent weird behaviour when the backup window is set to 0
  storage_size             = 5
  subnet_group_name        = local.db_subnet
  vpc_id                   = module.networking.vpc_id
  multi_az                 = var.environment == "prod" ? true : false
  name_suffix              = "v2"
  kms_key_id               = module.rds_kms_key.key_arn
  rds_parameter_group_name = "auth"
}

module "register_api_application" {
  source                = "./application"
  ci_account_id         = var.ci_account_id
  prefix                = "${local.prefix}-reg-api"
  region                = var.region
  container_port        = 3001
  egress_ports          = [80, 443, 5432, local.redis_port, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {}
  secrets = merge(
    {
      "DATABASE_URL" : module.secrets.secret_arns["RDS_API_V2_SERVICE_CONNECTION_STRING"],
      "DATABASE_READER_URL" : module.secrets.secret_arns["RDS_API_V2_SERVICE_READER_CONNECTION_STRING"],
      "EPB_UNLEASH_URI" : module.secrets.secret_arns["EPB_UNLEASH_URI"],
      "EPB_DATA_WAREHOUSE_QUEUES_URI" : module.secrets.secret_arns["EPB_DATA_WAREHOUSE_QUEUES_URI"]
      "EPB_AUTH_SERVER" : module.secrets.secret_arns["EPB_AUTH_SERVER"],
      "EPB_ADDRESSING_URL" : module.secrets.secret_arns["EPB_ADDRESSING_URL"]
    }
  )
  parameters = merge(
    module.parameter_store.parameter_arns,
    {
      "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_REGISTER_API"]
      "EPB_AUTH_CLIENT_ID"     = module.parameter_store.parameter_arns["REGISTER_API_EPB_AUTH_CLIENT_ID"],
      "EPB_AUTH_CLIENT_SECRET" = module.parameter_store.parameter_arns["REGISTER_API_EPB_AUTH_CLIENT_SECRET"]
    }
  )
  parameter_filter                   = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  has_exec_cmd_task                  = true
  enable_execute_command             = var.environment != "prod"
  deployment_minimum_healthy_percent = var.environment == "prod" ? 100 : 0
  vpc_id                             = module.networking.vpc_id
  fluentbit_ecr_url                  = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn               = module.fluentbit_config.config_arn
  fluentbit_bucket_arn               = module.fluentbit_config.bucket_arn
  private_subnet_ids                 = module.networking.private_subnet_ids
  health_check_path                  = "/healthcheck"
  additional_task_execution_role_policy_arns = {
    "Redis_access" : data.aws_iam_policy.elasticache_full_access.arn
  }
  aws_cloudwatch_log_group_id   = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name = module.logging.cloudwatch_log_group_name
  logs_bucket_name              = module.logging.logs_bucket_name
  logs_bucket_url               = module.logging.logs_bucket_url
  internal_alb_config = {
    ssl_certificate_arn = module.ssl_certificate.certificate_arn
  }
  front_door_config = {
    ssl_certificate_arn = module.ssl_certificate.certificate_arn
    cdn_certificate_arn = module.cdn_certificate.certificate_arn
    cdn_allowed_methods = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cdn_cached_methods  = ["GET", "HEAD", "OPTIONS"]
    cdn_cache_ttl       = 0
    cdn_aliases         = toset(["api.${var.domain_name}"])
    waf_alb_acl_arn     = module.waf_alb.waf_acl_arn
    waf_acl_arn         = module.waf.waf_acl_arn
    public_subnet_ids   = module.networking.public_subnet_ids
    path_based_routing_overrides = [
      # forward requests for auth tokens to the auth application
      {
        path_pattern     = ["/auth/*"]
        target_group_arn = module.auth_application.front_door_alb_extra_target_group_arns[0]
      }
    ]
    extra_lb_target_groups = 0
  }
  task_max_capacity                = var.task_max_capacity
  task_desired_capacity            = var.task_desired_capacity
  task_min_capacity                = var.task_min_capacity
  task_cpu                         = var.task_cpu
  task_memory                      = var.task_memory
  fargate_weighting                = var.environment == "prod" ? { standard : 10, spot : 0 } : { standard : 0, spot : 10 }
  cloudwatch_ecs_events_arn        = module.logging.cloudwatch_ecs_events_arn
  is_fluentbit_container_essential = var.environment == "intg" ? true : false
}

module "register_api_database_v2" {
  source                = "./aurora_rds"
  db_name               = "epb"
  instance_class        = var.environment == "intg" ? "db.t3.medium" : var.environment == "stag" ? "db.r5.large" : "db.r5.2xlarge"
  prefix                = "${local.prefix}-reg-api"
  postgres_version      = var.postgres_versions["register"]
  security_group_ids    = [module.register_api_application.ecs_security_group_id, module.bastion.security_group_id, module.scheduled_tasks_application.ecs_security_group_id, module.register_glue[0].glue_security_group_id]
  storage_backup_period = var.storage_backup_period
  subnet_group_name     = local.db_subnet
  vpc_id                = module.networking.vpc_id
  name_suffix           = "v2"
  kms_key_id            = module.rds_kms_key.key_arn
  instance_group_name   = "register"
  cluster_group_name    = var.environment == "prod" ? "register-cluster" : "register"
  max_worker_processes  = var.environment == "prod" ? 24 : 15
}
# The split between instance_group_name and cluster_group_name only exists because of inconsistent parameter group
# naming in production.
# TODO: make parameter group naming consistent across environments and remove the "-cluster" from the prod DB parameter
# group name, and reinstate a single "group_name" parameter to all "aurora_rds" modules in this file.

module "scheduled_tasks_application" {
  source                         = "./application"
  address_base_updater_ecr       = module.address_base_updater_ecr.ecr_url
  has_address_base_updater_image = true
  additional_task_execution_role_policy_arns = {
    "Redis_access" : data.aws_iam_policy.elasticache_full_access.arn
  }
  additional_task_role_policy_arns = {
    "LandmarkData_S3_access" : module.landmark_data.s3_read_access_policy_arn,
    "OnsPostcodeData_S3_access" : module.ons_postcode_data.s3_read_access_policy_arn,
    "OnsPostcodeData_S3_write_access" : module.ons_postcode_data.s3_write_access_policy_arn,
    "OpenDataExport_S3_access" : module.open_data_export.s3_write_access_policy_arn
  }
  aws_cloudwatch_log_group_id   = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name = module.logging.cloudwatch_log_group_name
  ci_account_id                 = var.ci_account_id
  container_port                = 80
  egress_ports                  = [80, 443, 5432, local.redis_port, var.parameters["LOGSTASH_PORT"]]
  enable_execute_command        = true
  environment_variables         = {}
  exec_cmd_task_cpu             = var.environment == "intg" ? 512 : 1024
  exec_cmd_task_ram             = var.environment == "intg" ? 2048 : 8192
  create_ecr                    = false
  external_ecr                  = module.register_api_application.ecr_repository_url
  fluentbit_ecr_url             = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn          = module.fluentbit_config.config_arn
  fluentbit_bucket_arn          = module.fluentbit_config.bucket_arn
  has_start_task                = false
  has_exec_cmd_task             = true
  has_target_tracking           = false
  health_check_path             = "/healthcheck"
  logs_bucket_name              = module.logging.logs_bucket_name
  logs_bucket_url               = module.logging.logs_bucket_url
  parameters = merge(
    module.parameter_store.parameter_arns,
    {
      "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_REGISTER_WORKER"]
      "EPB_AUTH_CLIENT_ID"     = module.parameter_store.parameter_arns["REGISTER_API_EPB_AUTH_CLIENT_ID"],
      "EPB_AUTH_CLIENT_SECRET" = module.parameter_store.parameter_arns["REGISTER_API_EPB_AUTH_CLIENT_SECRET"]
    }
  )
  parameter_filter   = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID", "NOTIFY_DATA_API_KEY", "NOTIFY_OPT_OUT_TEMPLATE_ID", "NOTIFY_DATA_DOWNLOAD_TEMPLATE_ID", "NOTIFY_OPT_OUT_EMAIL_RECIPIENT"]
  prefix             = "${local.prefix}-scheduled-tasks"
  private_subnet_ids = module.networking.private_subnet_ids
  region             = var.region
  secrets = merge(
    {
      "DATABASE_URL" : module.secrets.secret_arns["RDS_API_V2_SERVICE_CONNECTION_STRING"],
      "DATABASE_READER_URL" : module.secrets.secret_arns["RDS_API_V2_SERVICE_READER_CONNECTION_STRING"],
      "EPB_DATA_WAREHOUSE_QUEUES_URI" : module.secrets.secret_arns["EPB_DATA_WAREHOUSE_QUEUES_URI"],
      "EPB_UNLEASH_URI" : module.secrets.secret_arns["EPB_UNLEASH_URI"],
      "LANDMARK_DATA_BUCKET_NAME" : module.secrets.secret_arns["LANDMARK_DATA_BUCKET_NAME"],
      "ODE_BUCKET_NAME" : module.secrets.secret_arns["ODE_BUCKET_NAME"],
      "ONS_POSTCODE_BUCKET_NAME" : module.secrets.secret_arns["ONS_POSTCODE_BUCKET_NAME"]
      "EPB_AUTH_SERVER" : module.secrets.secret_arns["EPB_AUTH_SERVER"],
      "EPB_ADDRESSING_URL" : module.secrets.secret_arns["EPB_ADDRESSING_URL"]
    }
  )
  task_desired_capacity     = 0
  task_max_capacity         = 3
  task_min_capacity         = 0
  vpc_id                    = module.networking.vpc_id
  cloudwatch_ecs_events_arn = module.logging.cloudwatch_ecs_events_arn
}

module "warehouse_scheduled_tasks_application" {
  source            = "./application"
  ci_account_id     = var.ci_account_id
  has_start_task    = false
  has_exec_cmd_task = true
  prefix            = "${local.prefix}-warehouse-scheduled-tasks"
  region            = var.region
  container_port    = 80
  egress_ports      = [80, 443, 5432, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {
    "EPB_DATA_USER_CREDENTIAL_V2_TABLE_NAME" : try(module.epb_data_user_credentials.table_v2_name, "none")
    "KMS_KEY_ID" : module.data_frontend_kms_key.key_arn
    "DATA_SERVICE_URL" : var.data_service_url
  }
  secrets = {
    "DATABASE_URL" : module.secrets.secret_arns["RDS_WAREHOUSE_V2_CONNECTION_STRING"],
    "UD_BUCKET_NAME" : module.secrets.secret_arns["UD_BUCKET_NAME"],
  }
  parameters = merge(module.parameter_store.parameter_arns, {
    "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_DATA_WAREHOUSE"]
    "NOTIFY_DATA_API_KEY" : module.parameter_store.parameter_arns["NOTIFY_DATA_API_KEY"]
    "NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID" : module.parameter_store.parameter_arns["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]

  })
  vpc_id               = module.networking.vpc_id
  fluentbit_ecr_url    = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn = module.fluentbit_config.config_arn
  fluentbit_bucket_arn = module.fluentbit_config.bucket_arn
  private_subnet_ids   = module.networking.private_subnet_ids
  health_check_path    = "/healthcheck"
  additional_task_role_policy_arns = {
    "UserData_S3_access" : module.user_data.s3_write_access_policy_arn
    "DynamoDB_User_Credentials_read_access" : module.epb_data_user_credentials.dynamodb_read_policy_arn
  }
  aws_cloudwatch_log_group_id   = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name = module.logging.cloudwatch_log_group_name
  logs_bucket_name              = module.logging.logs_bucket_name
  logs_bucket_url               = module.logging.logs_bucket_url
  enable_execute_command        = true
  task_max_capacity             = 3
  task_desired_capacity         = 0
  task_min_capacity             = 0
  create_ecr                    = false
  external_ecr                  = module.warehouse_application.ecr_repository_url
  has_target_tracking           = false
  cloudwatch_ecs_events_arn     = module.logging.cloudwatch_ecs_events_arn
}

module "frontend_application" {
  source                             = "./application"
  ci_account_id                      = var.ci_account_id
  ci_role_id                         = module.access.ci_role_id
  prefix                             = "${local.prefix}-frontend"
  region                             = var.region
  container_port                     = 3001
  deployment_minimum_healthy_percent = var.environment == "intg" ? 0 : 100
  egress_ports                       = [80, 443, 5432, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {
    "GTM_PROPERTY_FINDING" : var.gtm_property_finding,
    "GTM_PROPERTY_GETTING" : var.gtm_property_getting,
  }
  secrets = {
    "EPB_API_URL" : module.secrets.secret_arns["EPB_API_URL"],
    "EPB_AUTH_SERVER" : module.secrets.secret_arns["EPB_AUTH_SERVER"],
    "EPB_UNLEASH_URI" : module.secrets.secret_arns["EPB_UNLEASH_URI"]
    "EPB_DATA_WAREHOUSE_API_URL" : module.secrets.secret_arns["EPB_DATA_WAREHOUSE_API_URL"]
  }
  parameters = merge(module.parameter_store.parameter_arns, {
    "EPB_AUTH_CLIENT_ID" : module.parameter_store.parameter_arns["FRONTEND_EPB_AUTH_CLIENT_ID"],
    "EPB_AUTH_CLIENT_SECRET" : module.parameter_store.parameter_arns["FRONTEND_EPB_AUTH_CLIENT_SECRET"]
    "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_FRONTEND"]
  })
  parameter_filter                           = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  vpc_id                                     = module.networking.vpc_id
  fluentbit_ecr_url                          = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn                       = module.fluentbit_config.config_arn
  fluentbit_bucket_arn                       = module.fluentbit_config.bucket_arn
  private_subnet_ids                         = module.networking.private_subnet_ids
  health_check_path                          = "/healthcheck"
  additional_task_execution_role_policy_arns = {}
  aws_cloudwatch_log_group_id                = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name              = module.logging.cloudwatch_log_group_name
  logs_bucket_name                           = module.logging.logs_bucket_name
  logs_bucket_url                            = module.logging.logs_bucket_url
  front_door_config = {
    ssl_certificate_arn = module.ssl_certificate.certificate_arn
    cdn_certificate_arn = module.cdn_certificate.certificate_arn
    cdn_allowed_methods = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cdn_cached_methods  = ["GET", "HEAD", "OPTIONS"]
    cdn_cache_ttl       = 60 # 1 minute
    cdn_aliases = toset([
      var.find_service_url,
      var.get_service_url
    ])
    waf_acl_arn                    = module.waf.waf_acl_arn
    waf_alb_acl_arn                = module.waf_alb.waf_acl_arn
    public_subnet_ids              = module.networking.public_subnet_ids
    path_based_routing_overrides   = []
    extra_lb_target_groups         = 0
    cdn_cache_cookie_behaviour     = "whitelist"
    cdn_cache_cookie_items         = ["cookie_consent"]
    cdn_include_static_error_pages = true
    error_pages_bucket_name        = module.error_pages.error_pages_bucket_name
  }
  task_max_capacity                = var.task_max_capacity
  task_desired_capacity            = var.task_desired_capacity
  task_min_capacity                = var.task_min_capacity
  task_cpu                         = var.task_cpu
  task_memory                      = var.task_memory
  enable_execute_command           = var.environment != "prod"
  fargate_weighting                = var.environment == "prod" ? { standard : 10, spot : 0 } : { standard : 0, spot : 10 }
  cloudwatch_ecs_events_arn        = module.logging.cloudwatch_ecs_events_arn
  is_fluentbit_container_essential = var.environment == "intg" ? true : false
  assets_bucket                    = true
}

module "data_frontend_application" {
  count                              = 1
  source                             = "./application"
  ci_account_id                      = var.ci_account_id
  ci_role_id                         = module.access.ci_role_id
  prefix                             = "${local.prefix}-data-frontend"
  region                             = var.region
  container_port                     = 3001
  deployment_minimum_healthy_percent = var.environment == "intg" ? 0 : 100
  egress_ports                       = [80, 443, 5432, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {
    "AWS_S3_USER_DATA_BUCKET_NAME" : module.user_data.bucket_name
    "EPB_DATA_USER_CREDENTIAL_V2_TABLE_NAME" : module.epb_data_user_credentials.table_v2_name
    "PUBLISHED_DWH_API_URL" : "https://api.${local.data_service_url}"
    "KMS_KEY_ID" : module.data_frontend_kms_key.key_arn
  }
  secrets = {
    "EPB_UNLEASH_URI" : module.secrets.secret_arns["EPB_UNLEASH_URI"]
    "SEND_DOWNLOAD_TOPIC_ARN" : module.secrets.secret_arns["EPB_DATA_FRONTEND_DELIVERY_SNS_ARN"]
    "SESSION_SECRET" : module.secrets.secret_arns["EPB_DATA_FRONTEND_SESSION_SECRET"]
    "EPB_AUTH_SERVER" : module.secrets.secret_arns["EPB_AUTH_SERVER"],
    "EPB_DATA_WAREHOUSE_API_URL" : module.secrets.secret_arns["EPB_DATA_WAREHOUSE_API_URL"]
    "ONELOGIN_CLIENT_ID" : module.secrets.secret_arns["ONELOGIN_CLIENT_ID"]
    "ONELOGIN_HOST_URL" : module.secrets.secret_arns["ONELOGIN_HOST_URL"]
    "ONELOGIN_TLS_KEYS" : module.secrets.secret_arns["ONELOGIN_TLS_KEYS"]
  }
  parameters = merge(module.parameter_store.parameter_arns, {
    "EPB_AUTH_CLIENT_ID" : module.parameter_store.parameter_arns["WAREHOUSE_EPB_AUTH_CLIENT_ID"],
    "EPB_AUTH_CLIENT_SECRET" : module.parameter_store.parameter_arns["WAREHOUSE_EPB_AUTH_CLIENT_SECRET"]
    "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_DATA_FRONTEND"]
    "NOTIFY_DATA_API_KEY" : module.parameter_store.parameter_arns["NOTIFY_DATA_API_KEY"]
    "NOTIFY_OPT_OUT_TEMPLATE_ID" : module.parameter_store.parameter_arns["NOTIFY_OPT_OUT_TEMPLATE_ID"]
    "NOTIFY_OPT_OUT_EMAIL_RECIPIENT" : module.parameter_store.parameter_arns["NOTIFY_OPT_OUT_EMAIL_RECIPIENT"]
  })
  parameter_filter                           = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  vpc_id                                     = module.networking.vpc_id
  fluentbit_ecr_url                          = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn                       = module.fluentbit_config.config_arn
  fluentbit_bucket_arn                       = module.fluentbit_config.bucket_arn
  private_subnet_ids                         = module.networking.private_subnet_ids
  health_check_path                          = "/healthcheck"
  additional_task_execution_role_policy_arns = {}
  additional_task_role_policy_arns = {
    "DataFrontendDelivery_SNS_access" : module.data_frontend_delivery[0].sns_write_access_policy_arn,
    "UseData_S3_access" : module.user_data.s3_read_access_policy_arn,
    "DynamoDB_User_Credentials_write_access" : module.epb_data_user_credentials.dynamodb_write_policy_arn,
    "DynamoDB_User_Credentials_read_access" : module.epb_data_user_credentials.dynamodb_read_policy_arn
  }
  aws_cloudwatch_log_group_id   = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name = module.logging.cloudwatch_log_group_name
  logs_bucket_name              = module.logging.logs_bucket_name
  logs_bucket_url               = module.logging.logs_bucket_url
  front_door_config = {
    ssl_certificate_arn = var.environment == "prod" ? module.ssl_certificate_epb_data.certificate_arn : module.ssl_certificate.certificate_arn
    cdn_certificate_arn = var.environment == "prod" ? module.cdn_certificate_epb_data.certificate_arn : module.cdn_certificate.certificate_arn
    cdn_allowed_methods = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cdn_cached_methods  = ["GET", "HEAD", "OPTIONS"]
    cdn_cache_ttl       = 60 # 1 minute
    cdn_aliases = toset([
      var.data_service_url,
    ])
    waf_acl_arn                    = module.waf.waf_acl_arn
    waf_alb_acl_arn                = module.waf_alb.waf_acl_arn
    public_subnet_ids              = module.networking.public_subnet_ids
    path_based_routing_overrides   = []
    extra_lb_target_groups         = 0
    cdn_cache_cookie_behaviour     = "whitelist"
    cdn_cache_cookie_items         = ["cookie_consent", "epb_data.session", "state", "nonce"]
    cdn_include_static_error_pages = true
    error_pages_bucket_name        = module.error_pages.error_pages_bucket_name
    s3_origin_bucket_name          = module.epb_dwh_api_swagger_docs.bucket_name
    s3_origin_route                = "/api-documentation"
    s3_origin_domain_name          = module.epb_dwh_api_swagger_docs.bucket_regional_domain_name

  }
  task_max_capacity                = var.task_max_capacity
  task_desired_capacity            = var.task_desired_capacity
  task_min_capacity                = var.task_min_capacity
  task_cpu                         = var.task_cpu
  task_memory                      = var.task_memory
  enable_execute_command           = var.environment != "prod"
  fargate_weighting                = var.environment == "prod" ? { standard : 10, spot : 0 } : { standard : 0, spot : 10 }
  cloudwatch_ecs_events_arn        = module.logging.cloudwatch_ecs_events_arn
  is_fluentbit_container_essential = var.environment == "intg" ? true : false
  assets_bucket                    = true
}

module "warehouse_application" {
  source                = "./application"
  ci_account_id         = var.ci_account_id
  prefix                = "${local.prefix}-warehouse"
  region                = var.region
  container_port        = 80
  egress_ports          = [80, 443, 5432, local.redis_port, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {}
  has_exec_cmd_task     = true
  secrets = {
    "DATABASE_URL" : module.secrets.secret_arns["RDS_WAREHOUSE_V2_CONNECTION_STRING"],
    "EPB_API_URL" : module.secrets.secret_arns["EPB_API_URL"],
    "EPB_AUTH_SERVER" : module.secrets.secret_arns["EPB_AUTH_SERVER"],
    "EPB_QUEUES_URI" : module.secrets.secret_arns["EPB_QUEUES_URI"],
    "EPB_UNLEASH_URI" : module.secrets.secret_arns["EPB_UNLEASH_URI"]
  }
  parameters = merge(module.parameter_store.parameter_arns, {
    "EPB_AUTH_CLIENT_ID" : module.parameter_store.parameter_arns["WAREHOUSE_EPB_AUTH_CLIENT_ID"],
    "EPB_AUTH_CLIENT_SECRET" : module.parameter_store.parameter_arns["WAREHOUSE_EPB_AUTH_CLIENT_SECRET"]
    "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_DATA_WAREHOUSE"]
    "NOTIFY_CLIENT_API_KEY" : module.parameter_store.parameter_arns["NOTIFY_CLIENT_API_KEY"]
    "NOTIFY_EMAIL_RECIPIENT" : module.parameter_store.parameter_arns["NOTIFY_EMAIL_RECIPIENT"]
    "NOTIFY_TEMPLATE_ID" : module.parameter_store.parameter_arns["NOTIFY_TEMPLATE_ID"]
  })
  parameter_filter     = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  vpc_id               = module.networking.vpc_id
  fluentbit_ecr_url    = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn = module.fluentbit_config.config_arn
  fluentbit_bucket_arn = module.fluentbit_config.bucket_arn
  private_subnet_ids   = module.networking.private_subnet_ids
  health_check_path    = null
  additional_task_role_policy_arns = {
    "WarehouseDocumentExport_S3_access" : module.warehouse_document_export.s3_write_access_policy_arn
  }
  additional_task_execution_role_policy_arns = {
    "Redis_access" : data.aws_iam_policy.elasticache_full_access.arn
  }
  aws_cloudwatch_log_group_id      = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name    = module.logging.cloudwatch_log_group_name
  logs_bucket_name                 = module.logging.logs_bucket_name
  logs_bucket_url                  = module.logging.logs_bucket_url
  enable_execute_command           = true
  fargate_weighting                = { standard : 0, spot : 10 }
  has_target_tracking              = false
  cloudwatch_ecs_events_arn        = module.logging.cloudwatch_ecs_events_arn
  is_fluentbit_container_essential = var.environment == "intg" ? true : false
}

module "warehouse_api_application" {
  source         = "./application"
  ci_account_id  = var.ci_account_id
  prefix         = "${local.prefix}-warehouse-api"
  region         = var.region
  container_port = 3001
  egress_ports   = [80, 443, 5432, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {
    "AWS_S3_USER_DATA_BUCKET_NAME" : module.user_data.bucket_name,
    "EPB_DATA_USER_CREDENTIAL_V2_TABLE_NAME" : try(module.epb_data_user_credentials.table_v2_name, "none"),
  }
  secrets = {
    "DATABASE_URL" : module.secrets.secret_arns["RDS_WAREHOUSE_V2_READER_CONNECTION_STRING"],
    "EPB_AUTH_CLIENT_ID" : module.parameter_store.parameter_arns["WAREHOUSE_EPB_AUTH_CLIENT_ID"],
    "EPB_AUTH_CLIENT_SECRET" : module.parameter_store.parameter_arns["WAREHOUSE_EPB_AUTH_CLIENT_SECRET"]
    "EPB_AUTH_SERVER" : module.secrets.secret_arns["EPB_AUTH_SERVER"],
    "EPB_UNLEASH_URI" : module.secrets.secret_arns["EPB_UNLEASH_URI"]
  }
  parameters = merge(module.parameter_store.parameter_arns, {
    "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_REGISTER_API"]
  })
  parameter_filter     = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  has_exec_cmd_task    = true
  vpc_id               = module.networking.vpc_id
  fluentbit_ecr_url    = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn = module.fluentbit_config.config_arn
  fluentbit_bucket_arn = module.fluentbit_config.bucket_arn
  private_subnet_ids   = module.networking.private_subnet_ids
  health_check_path    = "/healthcheck"
  additional_task_role_policy_arns = {
    "UserData_S3_access" : module.user_data.s3_read_access_policy_arn
    "DynamoDB_User_Credentials_read_access" : module.epb_data_user_credentials.dynamodb_read_policy_arn
    "DynamoDB_User_Credentials_update_access" : module.epb_data_user_credentials.dynamodb_update_policy_arn
  }
  aws_cloudwatch_log_group_id        = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name      = module.logging.cloudwatch_log_group_name
  deployment_minimum_healthy_percent = var.environment == "intg" ? 0 : 100
  logs_bucket_name                   = module.logging.logs_bucket_name
  logs_bucket_url                    = module.logging.logs_bucket_url
  enable_execute_command             = true
  internal_alb_config = {
    ssl_certificate_arn = module.ssl_certificate.certificate_arn
  }
  front_door_config = {
    authorization_header_function  = true
    cdn_cache_headers              = ["Authorization"]
    cdn_certificate_arn            = module.cdn_certificate_epb_data.certificate_arn
    cdn_allowed_methods            = ["GET", "HEAD", "OPTIONS"]
    cdn_cached_methods             = ["GET", "HEAD", "OPTIONS"]
    cdn_cache_ttl                  = 60 # 1 minute
    cdn_cache_cookie_behaviour     = "none"
    cdn_aliases                    = toset(["api.${local.data_service_url}"])
    cdn_include_static_error_pages = true
    extra_lb_target_groups         = 0
    error_pages_bucket_name        = module.error_pages.error_pages_bucket_name
    public_subnet_ids              = module.networking.public_subnet_ids
    path_based_routing_overrides   = []
    ssl_certificate_arn            = module.ssl_certificate_epb_data.certificate_arn
    waf_acl_arn                    = module.waf.waf_acl_arn
    waf_alb_acl_arn                = module.waf_alb.waf_acl_arn
  }
  task_max_capacity                = var.task_max_capacity
  task_desired_capacity            = var.task_desired_capacity
  task_min_capacity                = var.task_min_capacity
  task_cpu                         = var.task_cpu
  task_memory                      = var.task_memory
  fargate_weighting                = var.environment == "prod" ? { standard : 10, spot : 0 } : { standard : 0, spot : 10 }
  cloudwatch_ecs_events_arn        = module.logging.cloudwatch_ecs_events_arn
  is_fluentbit_container_essential = var.environment == "intg" ? true : false
}

module "warehouse_database_v2" {
  source                = "./aurora_rds"
  db_name               = "epb"
  instance_class        = "db.serverless"
  postgres_version      = var.postgres_versions["warehouse"]
  prefix                = "${local.prefix}-warehouse"
  security_group_ids    = local.dwh_security_groups
  storage_backup_period = var.storage_backup_period
  subnet_group_name     = local.db_subnet
  vpc_id                = module.networking.vpc_id
  scaling_configuration = var.environment == "intg" ? { max_capacity = 16, min_capacity = 0.5 } : { max_capacity = 64, min_capacity = 8 }
  name_suffix           = "v2"
  kms_key_id            = module.rds_kms_key.key_arn
  instance_group_name   = "warehouse"
  cluster_group_name    = "warehouse"
}

module "warehouse_redis" {
  source = "./elasticache"

  prefix                        = "${local.prefix}-warehouse"
  aws_cloudwatch_log_group_name = module.logging.cloudwatch_log_group_name
  redis_port                    = local.redis_port
  subnet_ids                    = module.networking.private_subnet_ids
  subnet_cidr                   = module.networking.private_subnet_cidr
  vpc_id                        = module.networking.vpc_id
}

module "addressing_application" {
  count                 = 1
  source                = "./application"
  ci_account_id         = var.ci_account_id
  prefix                = "${local.prefix}-addressing"
  region                = var.region
  container_port        = 3001
  egress_ports          = [80, 443, 5432, var.parameters["LOGSTASH_PORT"]]
  environment_variables = {}
  secrets = {
    "DATABASE_URL" : module.secrets.secret_arns["RDS_ADDRESSING_CONNECTION_STRING"],
    "DATABASE_READER_URL" : module.secrets.secret_arns["RDS_ADDRESSING_READER_CONNECTION_STRING"],
  }
  parameters = merge(module.parameter_store.parameter_arns, {
    "SENTRY_DSN" : module.parameter_store.parameter_arns["SENTRY_DSN_ADDRESSING"]
  })
  parameter_filter                   = ["NOTIFY_DATA_EMAIL_USERS_TEMPLATE_ID"]
  has_exec_cmd_task                  = true
  deployment_minimum_healthy_percent = var.environment == "intg" ? 0 : 100
  vpc_id                             = module.networking.vpc_id
  fluentbit_ecr_url                  = module.fluentbit_config.fluentbit_ecr_url
  fluentbit_config_arn               = module.fluentbit_config.config_arn
  fluentbit_bucket_arn               = module.fluentbit_config.bucket_arn
  private_subnet_ids                 = module.networking.private_subnet_ids
  health_check_path                  = "/healthcheck"
  aws_cloudwatch_log_group_id        = module.logging.cloudwatch_log_group_id
  aws_cloudwatch_log_group_name      = module.logging.cloudwatch_log_group_name
  logs_bucket_name                   = module.logging.logs_bucket_name
  logs_bucket_url                    = module.logging.logs_bucket_url
  internal_alb_config = {
    ssl_certificate_arn = module.ssl_certificate.certificate_arn
  }

  task_max_capacity                = var.task_max_capacity
  task_desired_capacity            = var.task_desired_capacity
  task_min_capacity                = var.task_min_capacity
  task_cpu                         = var.task_cpu
  task_memory                      = var.task_memory
  fargate_weighting                = var.environment == "prod" ? { standard : 10, spot : 0 } : { standard : 0, spot : 10 }
  cloudwatch_ecs_events_arn        = module.logging.cloudwatch_ecs_events_arn
  is_fluentbit_container_essential = var.environment == "intg" ? true : false
}

module "addressing_database" {
  count                 = 1
  source                = "./aurora_rds"
  db_name               = "epb"
  instance_class        = "db.serverless"
  prefix                = "${local.prefix}-addressing"
  postgres_version      = var.postgres_versions["addressing"]
  security_group_ids    = [module.addressing_glue[0].glue_security_group_id, module.bastion.security_group_id, module.addressing_application[0].ecs_security_group_id]
  scaling_configuration = var.environment != "prod" ? { max_capacity = 16, min_capacity = 0.5 } : { max_capacity = 64, min_capacity = 8 }
  storage_backup_period = var.storage_backup_period
  subnet_group_name     = local.db_subnet
  vpc_id                = module.networking.vpc_id
  kms_key_id            = module.rds_kms_key.key_arn
  instance_group_name   = "addressing"
  cluster_group_name    = "addressing"
}

module "bastion" {
  source    = "./bastion"
  subnet_id = module.networking.private_subnet_ids[0]
  vpc_id    = module.networking.vpc_id
}

# logging and alerts

module "logging" {
  source                    = "./logging"
  prefix                    = local.prefix
  region                    = var.region
  is_cloudwatch_insights_on = 1
  memory_size               = var.environment == "prod" ? 256 : 128
}

module "alerts" {
  source                     = "./alerts"
  prefix                     = local.prefix
  region                     = var.region
  environment                = var.parameters["STAGE"]
  slack_webhook_url          = var.parameters["EPB_TEAM_SLACK_URL"]
  main_slack_alerts          = var.environment == "intg" ? 1 : 0
  main_slack_webhook_url     = var.parameters["EPB_TEAM_MAIN_SLACK_URL"]
  glue_to_main_slack_alerts  = var.environment == "prod" ? true : false
  cloudtrail_log_group_name  = module.logging.cloudtrail_log_group_name
  cloudwatch_ecs_events_name = module.logging.cloudwatch_ecs_events_name
  lambda_functions           = module.data_frontend_delivery[0].lambda_function_names
  ecs_services = {
    api_service = {
      cluster_name = module.register_api_application.ecs_cluster_name
      service_name = module.register_api_application.ecs_service_name
    },
    auth_service = {
      cluster_name = module.auth_application.ecs_cluster_name
      service_name = module.auth_application.ecs_service_name
    },
    frontend = {
      cluster_name = module.frontend_application.ecs_cluster_name
      service_name = module.frontend_application.ecs_service_name
    },
    data_frontend = {
      cluster_name = module.data_frontend_application[0].ecs_cluster_name
      service_name = module.data_frontend_application[0].ecs_service_name
    },
    toggles = {
      cluster_name = module.toggles_application.ecs_cluster_name
      service_name = module.toggles_application.ecs_service_name
    },
    warehouse = {
      cluster_name = module.warehouse_application.ecs_cluster_name
      service_name = module.warehouse_application.ecs_service_name
    },
    warehouse_api = {
      cluster_name = module.warehouse_api_application.ecs_cluster_name
      service_name = module.warehouse_api_application.ecs_service_name
    },
    addressing_api = {
      cluster_name = module.addressing_application[0].ecs_cluster_name
      service_name = module.addressing_application[0].ecs_service_name
    },
  }

  exec_cmd_tasks = {
    auth_service          = module.auth_application.ecs_exec_cmd_task_family
    reg_api_service       = module.register_api_application.ecs_exec_cmd_task_family
    scheduled_tasks       = module.scheduled_tasks_application.ecs_exec_cmd_task_family
    warehouse_service     = module.warehouse_application.ecs_exec_cmd_task_family
    warehouse_api_service = module.warehouse_api_application.ecs_exec_cmd_task_family
  }

  rds_instances = {
    auth_service = module.auth_database_v2.rds_instance_identifier
    toggles      = module.toggles_database_v2.rds_instance_identifier
  }

  rds_clusters = {
    warehouse      = module.warehouse_database_v2.rds_cluster_identifier
    api_service_v2 = module.register_api_database_v2.rds_cluster_identifier
  }

  albs = {
    auth                    = module.auth_application.front_door_alb_arn_suffix
    auth_internal           = module.auth_application.internal_alb_arn_suffix
    register_api            = module.register_api_application.front_door_alb_arn_suffix
    register_api_internal   = module.register_api_application.internal_alb_arn_suffix
    toggles                 = module.toggles_application.front_door_alb_arn_suffix
    toggles_internal        = module.toggles_application.internal_alb_arn_suffix
    frontend                = module.frontend_application.front_door_alb_arn_suffix
    data_frontend           = module.data_frontend_application[0].front_door_alb_arn_suffix
    dwh_api                 = module.warehouse_api_application.front_door_alb_arn_suffix
    dwh_api_internal        = module.warehouse_api_application.internal_alb_arn_suffix
    addressing_api_internal = module.addressing_application[0].internal_alb_arn_suffix
  }
}

module "open_data_export" {
  source = "./s3_bucket_data_export"
  prefix = "${local.prefix}-open-data-export"
}

module "warehouse_document_export" {
  source = "./s3_bucket_data_export"
  prefix = "${local.prefix}-warehouse-document-export"
}

module "ons_postcode_data" {
  source = "./s3_bucket"
  prefix = "${local.prefix}-ons-postcode-data"
}

module "landmark_data" {
  source = "./s3_bucket"
  prefix = "${local.prefix}-landmark-data"
}

module "user_data" {
  source           = "./s3_bucket"
  prefix           = "${local.prefix}-user-data"
  lifecycle_prefix = "/output"
  expiration_days  = 7
}

module "ngd_data" {
  count  = 1
  source = "./s3_bucket"
  prefix = "${local.prefix}-ngd-data"
}

module "scotland_metadata" {
  count  = 1
  source = "./s3_bucket"
  prefix = "${local.prefix}-scotland-metadata"
}


locals {
  register_origins = ["https://${var.get_service_url}", "https://${var.find_service_url}"]
  allowed_origins  = var.environment == "prod" ? local.register_origins : concat(local.register_origins, ["https://${var.data_service_url}"])
}

module "error_pages" {
  source = "./error_pages"
  prefix = "${local.prefix}-error-pages"
  oai_iam_arns = [
    module.frontend_application.oai_iam_arn,
    module.data_frontend_application[0].oai_iam_arn,
    module.warehouse_api_application.oai_iam_arn,
  ]
  allowed_origins = local.allowed_origins
}

module "legacy_domain_redirect" {
  source              = "./legacy_domain_redirect"
  count               = var.environment == "prod" ? 1 : 0
  cdn_certificate_arn = module.cdn_certificate.certificate_arn
  waf_acl_arn         = module.waf.waf_acl_arn
}

module "dashboard" {
  source      = "./dashboard"
  environment = var.environment
  region      = var.region
  albs = {
    auth             = module.auth_application.front_door_alb_arn_suffix
    auth_internal    = module.auth_application.internal_alb_arn_suffix
    reg_api          = module.register_api_application.front_door_alb_arn_suffix
    reg_api_internal = module.register_api_application.internal_alb_arn_suffix
    toggles          = module.toggles_application.front_door_alb_arn_suffix
    toggles_internal = module.toggles_application.internal_alb_arn_suffix
    frontend         = module.frontend_application.front_door_alb_arn_suffix
    warehouse_api    = module.warehouse_api_application.front_door_alb_arn_suffix
    data_frontend    = module.data_frontend_application[0].front_door_alb_arn_suffix
  }
  target_groups = {
    reg_api                = module.register_api_application.front_door_alb_tg_arn_suffix
    reg_api_internal       = module.register_api_application.internal_alb_tg_arn_suffix
    frontend               = module.frontend_application.front_door_alb_tg_arn_suffix
    warehouse_api          = module.warehouse_api_application.front_door_alb_tg_arn_suffix
    warehouse_api_internal = module.warehouse_api_application.internal_alb_tg_arn_suffix
    data_frontend          = module.data_frontend_application[0].front_door_alb_tg_arn_suffix
  }
  cloudfront_distribution_ids = {
    auth          = module.auth_application.cloudfront_distribution_ids[0]
    reg           = module.register_api_application.cloudfront_distribution_ids[0]
    toggles       = module.toggles_application.cloudfront_distribution_ids[0]
    frontend_0    = module.frontend_application.cloudfront_distribution_ids[0]
    frontend_1    = module.frontend_application.cloudfront_distribution_ids[1]
    data_frontend = module.frontend_application.cloudfront_distribution_ids[0]
    warehouse_api = module.warehouse_api_application.cloudfront_distribution_ids[0]
  }
}

module "schedule_task_role" {
  source = "./scheduled_tasks/"
  prefix = local.prefix

}

module "register_schedule_tasks" {
  source = "./register_scheduled_tasks"
  app_containers = {
    register_container_name     = module.scheduled_tasks_application.migration_container_name
    register_task_arn           = module.scheduled_tasks_application.ecs_task_exec_arn
    address_base_container_name = module.scheduled_tasks_application.address_base_updater_container_name
    address_base_task_arn       = module.scheduled_tasks_application.address_base_ecs_task_exec_arn
  }
  prefix                = local.prefix
  cluster_arn           = module.scheduled_tasks_application.ecs_cluster_arn
  security_group_id     = module.scheduled_tasks_application.ecs_security_group_id
  private_db_subnet_ids = module.networking.private_db_subnet_ids
  private_subnet_ids    = module.networking.private_subnet_ids
  event_rule_arn        = module.schedule_task_role.ecs_events_arn

}

module "warehouse_schedule_tasks" {
  source            = "./warehouse_scheduled_tasks"
  prefix            = local.prefix
  cluster_arn       = module.warehouse_scheduled_tasks_application.ecs_cluster_arn
  security_group_id = module.warehouse_scheduled_tasks_application.ecs_security_group_id
  vpc_subnet_ids    = module.networking.private_db_subnet_ids
  task_arn          = module.warehouse_scheduled_tasks_application.ecs_task_exec_arn
  container_name    = module.warehouse_scheduled_tasks_application.migration_container_name
  event_rule_arn    = module.schedule_task_role.ecs_events_arn
}

module "address_base_updater_ecr" {
  source              = "./ecr"
  ecr_repository_name = "${local.prefix}-address-base-updater-ecr"
}

module "rds_kms_key" {
  source               = "./kms"
  prefix               = local.prefix
  environment          = var.environment
  external_account_ids = compact([var.backup_account_id, var.environment == "intg" ? var.dev_account_id : null])
  description          = "KMS key for RDS encryption"
  alias_suffix         = "rds-custom-encryption-key"
  policy_id_suffix     = "rds-2"
  via_services         = ["rds.${var.region}.amazonaws.com", "backup.${var.region}.amazonaws.com"]
}

module "data_frontend_kms_key" {
  source      = "./kms"
  prefix      = local.prefix
  environment = var.environment

  description      = "KMS key for Data Frontend user encryption"
  alias_suffix     = "data-frontend-custom-encryption-key"
  policy_id_suffix = "data-frontend"
  via_services     = []
}

module "data_frontend_delivery_kms_key" {
  source      = "./kms"
  prefix      = local.prefix
  environment = var.environment
  region      = var.region

  description               = "KMS key for Data Frontend delivery SNS/SQS encryption"
  alias_suffix              = "data-frontend-delivery-sns-sqs-encryption-key"
  policy_id_suffix          = "data-frontend-delivery"
  via_services              = ["sns.${var.region}.amazonaws.com", "sqs.${var.region}.amazonaws.com"]
  enable_sns_kms_key_policy = true
}

module "backup_vault" {
  source = "./backup"
  prefix = local.prefix
  external_backup_vaults = concat(
    [{ account_id = var.backup_account_id }],
    contains(["intg", "sand"], var.environment) ? [{ account_id = var.dev_account_id }] : []
  )
  resources_to_backup_arn = [
    module.register_api_database_v2.rds_db_arn,
    module.auth_database_v2.rds_db_arn,
    module.toggles_database_v2.rds_db_arn,
    module.warehouse_database_v2.rds_db_arn,
    module.epb_data_user_credentials.dynamodb_arn,
    "arn:aws:s3:::${lookup(local.terraform_state_bucket_name_list, var.environment, null)}"
  ]
  kms_key_arn      = module.rds_kms_key.key_arn
  backup_frequency = var.environment == "prod" ? "cron(1 4 * * ? *)" : "cron(1 4 ? * wed *)"
}

module "data_frontend_delivery" {
  count                          = 1
  source                         = "./data_frontend_delivery"
  prefix                         = local.prefix
  athena_workgroup_arn           = module.data_warehouse_glue[0].athena_workgroup_arn
  glue_s3_bucket_read_policy_arn = module.data_warehouse_glue[0].glue_s3_bucket_read_policy_arn
  output_bucket_write_policy_arn = module.user_data.s3_write_access_policy_arn
  glue_catalog_name              = module.data_warehouse_glue[0].glue_catalog_name
  output_bucket_arn              = module.user_data.bucket_arn
  output_bucket_name             = module.user_data.bucket_name
  notify_environment = {
    "NOTIFY_DATA_API_KEY"              = var.parameters["NOTIFY_DATA_API_KEY"],
    "NOTIFY_DATA_DOWNLOAD_TEMPLATE_ID" = var.parameters["NOTIFY_DATA_TEMPLATE_ID"],
    "FRONTEND_URL"                     = "https://${var.data_service_url}",
  }
  kms_key_arn = module.data_frontend_delivery_kms_key.key_arn
}

module "data_warehouse_glue" {
  count                        = 1
  environment                  = var.environment
  source                       = "./glue_data_warehouse"
  prefix                       = local.prefix
  subnet_group_id              = module.networking.private_db_subnet_first_id
  db_instance                  = module.warehouse_database_v2.rds_db_reader_endpoint
  db_user                      = module.warehouse_database_v2.rds_db_username
  db_password                  = module.warehouse_database_v2.rds_db_password
  subnet_group_az              = module.networking.private_db_subnet_first_az
  vpc_id                       = module.networking.vpc_id
  output_bucket_name           = module.user_data.bucket_name
  output_bucket_read_policy    = module.user_data.s3_read_access_policy_arn
  output_bucket_write_policy   = module.user_data.s3_write_access_policy_arn
  ecs_cluster_arn              = module.warehouse_scheduled_tasks_application.ecs_cluster_arn
  ecs_task_exec_arn            = module.warehouse_scheduled_tasks_application.ecs_task_exec_arn
  ecs_migration_container_name = module.warehouse_scheduled_tasks_application.migration_container_name
  ecs_subnet_ids               = module.networking.private_db_subnet_ids
  ecs_security_group_id        = module.warehouse_scheduled_tasks_application.ecs_security_group_id
  ecs_task_role_arn            = module.warehouse_scheduled_tasks_application.ecs_role
  ecs_task_execution_role_arn  = module.warehouse_scheduled_tasks_application.ecs_task_execution_role_arn
}


module "addressing_glue" {
  count                      = 1
  source                     = "./glue_addressing"
  prefix                     = local.prefix
  module_prefix              = "addressing"
  subnet_group_id            = module.networking.private_db_subnet_first_id
  db_instance                = module.addressing_database[0].rds_db_writer_endpoint
  db_user                    = module.addressing_database[0].rds_db_username
  db_password                = module.addressing_database[0].rds_db_password
  db_name                    = module.addressing_database[0].rds_db_name
  subnet_group_az            = module.networking.private_db_subnet_first_az
  vpc_id                     = module.networking.vpc_id
  output_bucket_read_policy  = module.ngd_data[0].s3_read_access_policy_arn
  output_bucket_write_policy = module.ngd_data[0].s3_write_access_policy_arn
  storage_bucket             = module.ngd_data[0].bucket_name
  os_data_hub_api_key        = var.parameters["OS_DATA_HUB_API_KEY"]
  os_data_package_id         = var.parameters["OS_NGD_MONTHLY_DATA_PACKAGE_ID"]
}

module "register_glue" {
  count                     = 1
  source                    = "./glue_register"
  prefix                    = local.prefix
  module_prefix             = "register"
  subnet_group_id           = module.networking.private_db_subnet_first_id
  db_instance               = module.register_api_database_v2.rds_db_writer_endpoint
  db_user                   = module.register_api_database_v2.rds_db_username
  db_password               = module.register_api_database_v2.rds_db_password
  db_name                   = module.register_api_database_v2.rds_db_name
  db_port                   = 5432
  subnet_group_az           = module.networking.private_db_subnet_first_az
  vpc_id                    = module.networking.vpc_id
  storage_bucket            = module.scotland_metadata[0].bucket_name
  output_bucket_read_policy = module.scotland_metadata[0].s3_read_access_policy_arn
  python_modules            = "pg8000==1.31.6"
}

module "epb_data_user_credentials" {
  source          = "./dynamo_db"
  prefix          = local.prefix
  environment     = var.environment
  table_name      = "${local.prefix}-user-credentials"
  region          = var.region
  vpc_id          = module.networking.vpc_id
  route_table_ids = module.networking.route_table_ids
  ecs_roles = [
    module.warehouse_api_application.ecs_role,
    module.data_frontend_application[0].ecs_role,
    module.warehouse_scheduled_tasks_application.ecs_role
  ]
}

module "epb_dwh_api_swagger_docs" {
  source         = "./dwh_api_docs"
  bucket_name    = "${local.prefix}-dwh-api-swagger-docs"
  ci_account_id  = var.ci_account_id
  ci_role_id     = module.access.ci_role_id
  cloudfront_arn = try(module.data_frontend_application[0].cloudfront_distribution_ids[0]["arn"], "")
}

module "reboot_register_db_schedule" {
  source           = "./reboot_rds"
  prefix           = "epb-register"
  schedule_enabled = var.environment == "intg" ? true : false
  rds_reboot_aurora_instances = {
    reader = {
      instance_id = module.register_api_database_v2.rds_db_reader_id
      schedule    = "cron(0 12 2 7 ? 2026)"
    }

    writer = {
      instance_id = module.register_api_database_v2.rds_db_reader_id
      schedule    = "cron(11 16 2 7 ? 2026)"
    }

  }
}

module "reboot_auth_db_schedule" {
  source           = "./reboot_rds"
  prefix           = "epb-auth"
  schedule_enabled = var.environment == "intg" ? true : false
  rds_reboot_instance = {
    instance_id = module.auth_database_v2.rds_instance_identifier
    schedule    = "cron(41 16 2 7 ? 2026)"
  }
}

module "fluentbit_config" {
  source            = "./fluentbit_config"
  prefix            = local.prefix
  fluentbit_ecr_url = "public.ecr.aws/aws-observability/aws-for-fluent-bit:init-3.6.0"
}
