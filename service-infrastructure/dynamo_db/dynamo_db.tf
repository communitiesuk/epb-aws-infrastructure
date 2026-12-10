resource "aws_vpc_endpoint" "this" {
  vpc_id       = var.vpc_id
  service_name = "com.amazonaws.${var.region}.dynamodb"

  tags = {
    Environment = var.environment
  }

  route_table_ids = var.route_table_ids
}

locals {
  read_max_capacity  = var.environment == "prod" ? 20000 : 20
  write_max_capacity = var.environment == "prod" ? 1000 : 20
  read_min_capacity  = var.environment == "prod" ? 10 : 1
  write_min_capacity = var.environment == "prod" ? 10 : 1
  gsi_names = toset([
    aws_dynamodb_global_secondary_index.pk_index.index_name,
    aws_dynamodb_global_secondary_index.pk_index_full.index_name
  ])

}

resource "aws_dynamodb_table" "v2" {
  name           = "${var.table_name}-v2"
  billing_mode   = "PROVISIONED"
  read_capacity  = 20
  write_capacity = 20
  hash_key       = "UserId"
  range_key      = "Type"

  attribute {
    name = "UserId"
    type = "S"
  }

  attribute {
    name = "Type"
    type = "S"
  }

  attribute {
    name = "GSI1_PK"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = module.dynamodb_kms_key.key_arn
  }

  tags = {
    Name        = "${var.table_name}-v2"
    Environment = var.environment
  }

  deletion_protection_enabled = true

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      read_capacity,
      write_capacity
    ]
  }
}

resource "aws_dynamodb_global_secondary_index" "pk_index" {
  table_name = "${var.table_name}-v2"
  index_name = "GSI1_PK_Index"

  projection {
    projection_type = "KEYS_ONLY"
  }

  provisioned_throughput {
    write_capacity_units = 20
    read_capacity_units  = 20
  }

  key_schema {
    attribute_name = "GSI1_PK"
    attribute_type = "S"
    key_type       = "HASH"
  }

  lifecycle {
    ignore_changes = [provisioned_throughput]
  }
}

resource "aws_dynamodb_global_secondary_index" "pk_index_full" {
  table_name = aws_dynamodb_table.v2.name
  index_name = "GSI1_PK_Index_All"

  projection {
    projection_type = "ALL"
  }

  provisioned_throughput {
    write_capacity_units = 20
    read_capacity_units  = 20
  }

  key_schema {
    attribute_name = "GSI1_PK"
    attribute_type = "S"
    key_type       = "HASH"
  }

  lifecycle {
    ignore_changes = [provisioned_throughput]
  }
}

resource "aws_appautoscaling_target" "user_credentials_table_v2_read_target" {
  max_capacity       = local.read_max_capacity
  min_capacity       = local.read_min_capacity
  resource_id        = "table/${aws_dynamodb_table.v2.name}"
  scalable_dimension = "dynamodb:table:ReadCapacityUnits"
  service_namespace  = "dynamodb"
}

resource "aws_appautoscaling_target" "user_credentials_table_v2_write_target" {
  max_capacity       = local.write_max_capacity
  min_capacity       = local.write_min_capacity
  resource_id        = "table/${aws_dynamodb_table.v2.name}"
  scalable_dimension = "dynamodb:table:WriteCapacityUnits"
  service_namespace  = "dynamodb"
}

resource "aws_appautoscaling_policy" "user_credentials_table_v2_read_policy" {
  name               = "DynamoDBReadCapacityUtilization:${aws_appautoscaling_target.user_credentials_table_v2_read_target.resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.user_credentials_table_v2_read_target.resource_id
  scalable_dimension = aws_appautoscaling_target.user_credentials_table_v2_read_target.scalable_dimension
  service_namespace  = aws_appautoscaling_target.user_credentials_table_v2_read_target.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBReadCapacityUtilization"
    }

    target_value = 70
  }
}

resource "aws_appautoscaling_policy" "user_credentials_table_v2_write_policy" {
  name               = "DynamoDBWriteCapacityUtilization:${aws_appautoscaling_target.user_credentials_table_v2_write_target.resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.user_credentials_table_v2_write_target.resource_id
  scalable_dimension = aws_appautoscaling_target.user_credentials_table_v2_write_target.scalable_dimension
  service_namespace  = aws_appautoscaling_target.user_credentials_table_v2_write_target.service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBWriteCapacityUtilization"
    }

    target_value = 70
  }
}

resource "aws_appautoscaling_target" "user_credentials_v2_gsi_read_target" {
  for_each           = local.gsi_names
  max_capacity       = local.read_max_capacity
  min_capacity       = local.read_min_capacity
  resource_id        = "table/${aws_dynamodb_table.v2.name}/index/${each.value}"
  scalable_dimension = "dynamodb:index:ReadCapacityUnits"
  service_namespace  = "dynamodb"
}

resource "aws_appautoscaling_target" "user_credentials_v2_gsi_write_target" {
  for_each           = local.gsi_names
  max_capacity       = local.write_max_capacity
  min_capacity       = local.write_min_capacity
  resource_id        = "table/${aws_dynamodb_table.v2.name}/index/${each.value}"
  scalable_dimension = "dynamodb:index:WriteCapacityUnits"
  service_namespace  = "dynamodb"
}

resource "aws_appautoscaling_policy" "user_credentials_v2_gsi_read_policy" {
  for_each           = local.gsi_names
  name               = "DynamoDBReadCapacityUtilization:${aws_appautoscaling_target.user_credentials_v2_gsi_read_target[each.value].resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.user_credentials_v2_gsi_read_target[each.value].resource_id
  scalable_dimension = aws_appautoscaling_target.user_credentials_v2_gsi_read_target[each.value].scalable_dimension
  service_namespace  = aws_appautoscaling_target.user_credentials_v2_gsi_read_target[each.value].service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBReadCapacityUtilization"
    }
    target_value = 70
  }
}

resource "aws_appautoscaling_policy" "user_credentials_v2_gsi_write_policy" {
  for_each           = local.gsi_names
  name               = "DynamoDBWriteCapacityUtilization:${aws_appautoscaling_target.user_credentials_v2_gsi_write_target[each.value].resource_id}"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.user_credentials_v2_gsi_write_target[each.value].resource_id
  scalable_dimension = aws_appautoscaling_target.user_credentials_v2_gsi_write_target[each.value].scalable_dimension
  service_namespace  = aws_appautoscaling_target.user_credentials_v2_gsi_write_target[each.value].service_namespace

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "DynamoDBWriteCapacityUtilization"
    }
    target_value = 70
  }
}
