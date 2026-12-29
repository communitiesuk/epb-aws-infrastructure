resource "aws_wafv2_web_acl" "this" {
  name        = "${var.prefix}-waf-alb"
  description = "Web ACL to restrict traffic to ALBs"

  scope = "REGIONAL"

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
      metric_name                = "waf-alb-block-bad-input-metrics"
      sampled_requests_enabled   = false
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "waf-alb-metrics"
    sampled_requests_enabled   = false
  }

  lifecycle {
    prevent_destroy = true
  }
}