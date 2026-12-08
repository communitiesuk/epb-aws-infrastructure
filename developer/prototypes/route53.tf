# data source to fetch hosted zone info from domain name:
data "aws_route53_zone" "hosted_zone" {
  name = var.domain_name
}

data "aws_ec2_managed_prefix_list" "cloudfront_origin_facing" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

resource "random_password" "cloudfront_origin_header" {
  length  = 32
  special = false
}

# validate cert:
resource "aws_route53_record" "this" {
  for_each = {
    for d in aws_acm_certificate.cert.domain_validation_options : d.domain_name => {
      name   = d.resource_record_name
      record = d.resource_record_value
      type   = d.resource_record_type
    }
  }
  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = data.aws_route53_zone.hosted_zone.zone_id
}

resource "aws_acm_certificate_validation" "this" {
  provider                = aws.us-east
  certificate_arn         = aws_acm_certificate.cert.arn
  validation_record_fqdns = [for r in aws_route53_record.this : r.fqdn]
}

resource "aws_route53_record" "origin_validation" {
  for_each = {
    for d in aws_acm_certificate.origin.domain_validation_options : d.domain_name => {
      name   = d.resource_record_name
      record = d.resource_record_value
      type   = d.resource_record_type
    }
  }

  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = data.aws_route53_zone.hosted_zone.zone_id
}

resource "aws_acm_certificate_validation" "origin" {
  certificate_arn         = aws_acm_certificate.origin.arn
  validation_record_fqdns = [for r in aws_route53_record.origin_validation : r.fqdn]
}

# CloudFront connects to the ALB using this hostname, which matches the ALB certificate.
resource "aws_route53_record" "origin" {
  name    = aws_acm_certificate.origin.domain_name
  zone_id = data.aws_route53_zone.hosted_zone.zone_id
  type    = "A"

  alias {
    name                   = aws_lb.public.dns_name
    zone_id                = aws_lb.public.zone_id
    evaluate_target_health = true
  }
}

# creating A record for domain:
resource "aws_route53_record" "website_url" {
  name    = aws_acm_certificate.cert.domain_name
  zone_id = data.aws_route53_zone.hosted_zone.id
  type    = "A"
  alias {
    name                   = aws_cloudfront_distribution.prototypes_distribution.domain_name
    zone_id                = aws_cloudfront_distribution.prototypes_distribution.hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "website_url_ipv6" {
  name    = aws_acm_certificate.cert.domain_name
  zone_id = data.aws_route53_zone.hosted_zone.id
  type    = "AAAA"

  alias {
    name                   = aws_cloudfront_distribution.prototypes_distribution.domain_name
    zone_id                = aws_cloudfront_distribution.prototypes_distribution.hosted_zone_id
    evaluate_target_health = false
  }
}
