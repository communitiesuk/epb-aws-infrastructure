resource "aws_wafv2_web_acl" "this" {
  name        = "${var.prefix}-waf"
  description = "Web ACL to restrict traffic to CloudFront"

  scope = "CLOUDFRONT"

  default_action {
    allow {}
  }

  rule {
    name     = "AWS-AWSManagedRulesKnownBadInputsRuleSet"
    priority = 1

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-bad-input-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "AWS-AWSManagedRulesCommonRuleSet"
    priority = 2

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-common-threats-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "AWS-AWSManagedRulesAnonymousIpList"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAnonymousIpList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-anonymous-ips-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "AWS-AWSManagedRulesAmazonIpReputationList"
    priority = 4

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAmazonIpReputationList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-amazon-ip-reputation-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "AWS-AWSManagedRulesLinuxRuleSet"
    priority = 5

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesLinuxRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-linux-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "AWS-AWSManagedRulesUnixRuleSet"
    priority = 6

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesUnixRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-unix-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "allow-ip-rule"
    priority = 9

    action {
      allow {}
    }

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.allowed_ip_addresses.arn
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-allow-ip-rule-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "allow-ipv6-rule"
    priority = 10

    action {
      allow {}
    }

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.allowed_ipv6_addresses.arn
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-allow-ipv6-rule-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "block-ip-rule"
    priority = 11

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.forbidden_ip_addresses.arn
      }
    }

    action {
      block {}
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-ip-rule-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "block-ipv6-rule"
    priority = 12

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.forbidden_ipv6_addresses.arn
      }
    }

    action {
      block {}
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "waf-block-ipv6-rule-metrics"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "throttle-requests-rule"
    priority = 13

    statement {
      rate_based_statement {
        aggregate_key_type = "IP"
        limit              = var.environment == "stag" ? 1000000 : 1000
        scope_down_statement {
          not_statement {
            statement {
              byte_match_statement {
                positional_constraint = "CONTAINS"
                search_string         = "api.get-energy-performance-data"
                field_to_match {
                  single_header {
                    name = "host"
                  }
                }
                text_transformation {
                  priority = 0
                  type     = "LOWERCASE"
                }
              }

            }
          }
        }

      }
    }

    action {
      block {
        custom_response {
          response_code = 429
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "throttle-requests-rule"
      sampled_requests_enabled   = false
    }
  }

  rule {
    name     = "throttle-requests-rule-dwh-api"
    priority = 14

    statement {
      rate_based_statement {
        aggregate_key_type = "CUSTOM_KEYS"
        limit              = 6000

        custom_key {
          ip {}
        }

        custom_key {
          header {
            name = "authorization"
            text_transformation {
              priority = 0
              type     = "NONE"
            }
          }
        }

        scope_down_statement {
          byte_match_statement {
            positional_constraint = "CONTAINS"
            search_string         = "api.get-energy-performance-data"
            field_to_match {
              single_header {
                name = "host"
              }
            }
            text_transformation {
              priority = 0
              type     = "LOWERCASE"
            }
          }
        }
      }
    }

    action {
      block {
        custom_response {
          response_code = 429
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "throttle-requests-rule-dwh-api"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "throttle-requests-frontend-rule"
    priority = 16

    statement {
      rate_based_statement {
        aggregate_key_type = "IP"
        limit              = var.environment == "stag" ? 1000000 : 500
        scope_down_statement {
          not_statement {
            statement {
              or_statement {
                statement {
                  byte_match_statement {
                    positional_constraint = "CONTAINS"
                    search_string         = "/api"
                    field_to_match {
                      uri_path {}
                    }
                    text_transformation {
                      priority = 0
                      type     = "NONE"
                    }
                  }
                }
                statement {
                  byte_match_statement {
                    positional_constraint = "CONTAINS"
                    search_string         = "/auth"
                    field_to_match {
                      uri_path {}
                    }
                    text_transformation {
                      priority = 0
                      type     = "NONE"
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    action {
      block {
        custom_response {
          response_code = 429
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "throttle-requests-frontend-rule"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "throttle-requests-non-GB-IP-rule"
    priority = 17

    statement {
      rate_based_statement {
        aggregate_key_type = "IP"
        limit              = var.environment == "stag" ? 1000000 : 150

        scope_down_statement {
          and_statement {

            # Match requests NOT originating from GB
            statement {
              not_statement {
                statement {
                  geo_match_statement {
                    country_codes = ["GB"]
                  }
                }
              }
            }

            # Exclude requests to Data warehouse API
            statement {
              not_statement {
                statement {
                  byte_match_statement {
                    search_string         = "api.get-energy-performance-data"
                    positional_constraint = "STARTS_WITH"

                    field_to_match {
                      single_header {
                        name = "host"
                      }
                    }

                    text_transformation {
                      priority = 0
                      type     = "LOWERCASE"
                    }
                  }
                }
              }
            }

          }
        }
      }
    }

    action {
      block {
        custom_response {
          response_code = 429
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "throttle-requests-non-GB-IP-rule"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "waf-metrics"
    sampled_requests_enabled   = false
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_wafv2_ip_set" "allowed_ip_addresses" {
  name               = "${var.prefix}-waf-allowed-ip-addresses"
  description        = "IP Set allowed unthrottled access to the website and other services."
  ip_address_version = "IPV4"
  scope              = "CLOUDFRONT"
  addresses          = var.allowed_ip_addresses
}

resource "aws_wafv2_ip_set" "allowed_ipv6_addresses" {
  name        = "${var.prefix}-waf-allowed-ipv6-addresses"
  description = "IPV6 Set allowed unthrottled access to the website and other services"

  ip_address_version = "IPV6"
  scope              = "CLOUDFRONT"
  addresses          = var.allowed_ipv6_addresses
}

resource "aws_wafv2_ip_set" "forbidden_ip_addresses" {
  name               = "${var.prefix}-waf-forbidden-ip-addresses"
  description        = "IP Set forbidden access to the website and other services."
  ip_address_version = "IPV4"
  scope              = "CLOUDFRONT"
  addresses          = var.forbidden_ip_addresses
}

resource "aws_wafv2_ip_set" "forbidden_ipv6_addresses" {
  name        = "${var.prefix}-waf-forbidden-ipv6-addresses"
  description = "IPV6 Set forbidden access to the website and other services"

  ip_address_version = "IPV6"
  scope              = "CLOUDFRONT"
  addresses          = var.forbidden_ipv6_addresses
}
