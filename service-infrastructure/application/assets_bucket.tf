resource "aws_s3_bucket" "assets" {
  count  = var.assets_bucket ? 1 : 0
  bucket = "${var.prefix}-assets"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "assets" {
  count                   = length(aws_s3_bucket.assets)
  bucket                  = aws_s3_bucket.assets[count.index].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "assets" {
  count  = length(aws_s3_bucket.assets)
  bucket = aws_s3_bucket.assets[count.index].id

  rule {
    id     = "expire-in-one-year"
    status = "Enabled"

    expiration {
      days = 90
    }
  }
}

resource "aws_s3_bucket_policy" "assets" {
  count  = length(aws_s3_bucket.assets)
  bucket = aws_s3_bucket.assets[count.index].id
  policy = data.aws_iam_policy_document.assets.json
}

data "aws_iam_policy_document" "assets" {
  statement {
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = [for bucket in aws_s3_bucket.assets : "${bucket.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values = flatten([
        for front_door in module.front_door : [
          for cdn in front_door.cloudfront_distribution_ids : cdn.arn
        ]
      ])
    }
  }
}

resource "aws_iam_role_policy" "assets" {
  count = length(aws_s3_bucket.assets)
  name  = "ci-${var.prefix}-assets-policy"
  role  = var.ci_role_id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject"
        ]
        Resource = [for bucket in aws_s3_bucket.assets : "${bucket.arn}/*"]
      }
    ]
  })
}
