resource "aws_s3_bucket" "telemetry_storage" {
  bucket = "netwatch-raw-telemetry-dev"
}

resource "aws_dynamodb_table" "incidents" {
  name         = "netwatch-incidents-dev"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "PK"
  range_key    = "SK"

  attribute {
    name = "PK"
    type = "S"
  }

  attribute {
    name = "SK"
    type = "S"
  }

  attribute {
    name = "GSI1PK"
    type = "S"
  }

  attribute {
    name = "GSI1SK"
    type = "S"
  }

  global_secondary_index {
    name            = "IncidentsByTime"
    hash_key        = "GSI1PK"
    range_key       = "GSI1SK"
    projection_type = "ALL"
  }
}

resource "aws_cloudwatch_event_bus" "netwatch" {
  name = "netwatch-events-dev"
}

resource "aws_cloudwatch_event_rule" "incident_detected" {
  name           = "netwatch-incident-detected-dev"
  description    = "Matches incident events published by the diagnosis Lambda."
  event_bus_name = aws_cloudwatch_event_bus.netwatch.name

  event_pattern = jsonencode({
    source      = ["netwatch.diagnosis"]
    detail-type = ["IncidentDetected"]
  })
}

resource "aws_sns_topic" "network_alerts" {
  name = "netwatch-network-alerts-dev"
}

resource "aws_sns_topic_policy" "eventbridge_publish" {
  arn = aws_sns_topic.network_alerts.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowIncidentRuleToPublish"
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.network_alerts.arn
      Condition = {
        ArnEquals = {
          "aws:SourceArn" = aws_cloudwatch_event_rule.incident_detected.arn
        }
      }
    }]
  })
}

resource "aws_cloudwatch_event_target" "network_alerts" {
  rule           = aws_cloudwatch_event_rule.incident_detected.name
  event_bus_name = aws_cloudwatch_event_bus.netwatch.name
  arn            = aws_sns_topic.network_alerts.arn

  depends_on = [aws_sns_topic_policy.eventbridge_publish]
}

data "archive_file" "telemetry_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/build/telemetry"
  output_path = "${path.module}/.terraform/telemetry.zip"
}

data "archive_file" "diagnosis_lambda" {
  type        = "zip"
  source_file = "${path.module}/../../../services/diagnosis/main.py"
  output_path = "${path.module}/.terraform/diagnosis.zip"
}

data "archive_file" "ai_analyst_lambda" {
  type        = "zip"
  source_file = "${path.module}/../../../services/ai-analyst/main.py"
  output_path = "${path.module}/.terraform/ai-analyst.zip"
}

resource "aws_iam_role" "lambda_execution" {
  name = "netwatch-lambda-execution-dev"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role" "diagnosis_execution" {
  name = "netwatch-diagnosis-execution-dev"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role" "ai_analyst_execution" {
  name = "netwatch-ai-analyst-execution-dev"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "diagnosis_logs" {
  role       = aws_iam_role.diagnosis_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "ai_analyst_logs" {
  role       = aws_iam_role.ai_analyst_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "ai_analyst_storage" {
  name = "netwatch-ai-analyst-storage-dev"
  role = aws_iam_role.ai_analyst_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "UpdateIncidentExplanation"
      Effect   = "Allow"
      Action   = ["dynamodb:UpdateItem"]
      Resource = aws_dynamodb_table.incidents.arn
    }]
  })
}

resource "aws_iam_role_policy" "diagnosis_storage" {
  name = "netwatch-diagnosis-storage-dev"
  role = aws_iam_role.diagnosis_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteIncidentRecords"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem"]
        Resource = aws_dynamodb_table.incidents.arn
      },
      {
        Sid      = "StoreRawTelemetry"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${aws_s3_bucket.telemetry_storage.arn}/raw-telemetry/*"
      }
    ]
  })
}

resource "aws_iam_role_policy" "diagnosis_events" {
  name = "netwatch-diagnosis-events-dev"
  role = aws_iam_role.diagnosis_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "PublishIncidentEvents"
      Effect   = "Allow"
      Action   = ["events:PutEvents"]
      Resource = aws_cloudwatch_event_bus.netwatch.arn
    }]
  })
}

resource "aws_lambda_function" "telemetry" {
  function_name    = "netwatch-telemetry-dev"
  role             = aws_iam_role.lambda_execution.arn
  runtime          = "provided.al2023"
  handler          = "bootstrap"
  filename         = data.archive_file.telemetry_lambda.output_path
  source_code_hash = data.archive_file.telemetry_lambda.output_base64sha256
  architectures    = ["x86_64"]
  timeout          = 15
  memory_size      = 128
}

resource "aws_lambda_function" "diagnosis" {
  function_name    = "netwatch-diagnosis-dev"
  role             = aws_iam_role.diagnosis_execution.arn
  runtime          = "python3.12"
  handler          = "main.lambda_handler"
  filename         = data.archive_file.diagnosis_lambda.output_path
  source_code_hash = data.archive_file.diagnosis_lambda.output_base64sha256
  timeout          = 5
  memory_size      = 128

  environment {
    variables = {
      INCIDENTS_TABLE  = aws_dynamodb_table.incidents.name
      TELEMETRY_BUCKET = aws_s3_bucket.telemetry_storage.bucket
      EVENT_BUS_NAME   = aws_cloudwatch_event_bus.netwatch.name
    }
  }
}

resource "aws_lambda_function" "ai_analyst" {
  function_name    = "ai-analyst"
  role             = aws_iam_role.ai_analyst_execution.arn
  runtime          = "python3.12"
  handler          = "main.lambda_handler"
  filename         = data.archive_file.ai_analyst_lambda.output_path
  source_code_hash = data.archive_file.ai_analyst_lambda.output_base64sha256
  timeout          = 5
  memory_size      = 128

  environment {
    variables = {
      INCIDENTS_TABLE = aws_dynamodb_table.incidents.name
    }
  }
}

resource "aws_cloudwatch_log_group" "ai_analyst" {
  name              = "/aws/lambda/ai-analyst"
  retention_in_days = 14
}

resource "aws_lambda_permission" "eventbridge_ai_analyst" {
  statement_id  = "AllowIncidentRuleInvokeAIAnalyst"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ai_analyst.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.incident_detected.arn
}

resource "aws_cloudwatch_event_target" "ai_analyst" {
  rule           = aws_cloudwatch_event_rule.incident_detected.name
  event_bus_name = aws_cloudwatch_event_bus.netwatch.name
  arn            = aws_lambda_function.ai_analyst.arn

  depends_on = [aws_lambda_permission.eventbridge_ai_analyst]
}

resource "aws_cloudwatch_log_group" "telemetry" {
  name              = "/aws/lambda/netwatch-telemetry-dev"
  retention_in_days = 14
}

resource "aws_cloudwatch_log_group" "diagnosis" {
  name              = "/aws/lambda/netwatch-diagnosis-dev"
  retention_in_days = 14
}

resource "aws_apigatewayv2_api" "netwatch" {
  name          = "netwatch-api-dev"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "telemetry" {
  api_id                 = aws_apigatewayv2_api.netwatch.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.telemetry.invoke_arn
  integration_method     = "POST"
  payload_format_version = "2.0"
  timeout_milliseconds   = 29000
}

resource "aws_apigatewayv2_route" "diagnose" {
  api_id    = aws_apigatewayv2_api.netwatch.id
  route_key = "POST /diagnose"
  target    = "integrations/${aws_apigatewayv2_integration.telemetry.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.netwatch.id
  name        = "$default"
  auto_deploy = true

  depends_on = [aws_apigatewayv2_route.diagnose]
}

resource "aws_lambda_permission" "api_gateway_telemetry" {
  statement_id  = "AllowHttpApiInvokeTelemetry"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.telemetry.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.netwatch.execution_arn}/*/*"
}

output "telemetry_lambda_name" {
  value = aws_lambda_function.telemetry.function_name
}

output "diagnosis_lambda_name" {
  value = aws_lambda_function.diagnosis.function_name
}

output "ai_analyst_lambda_name" {
  value = aws_lambda_function.ai_analyst.function_name
}

output "incidents_table_name" {
  value = aws_dynamodb_table.incidents.name
}

output "telemetry_bucket_name" {
  value = aws_s3_bucket.telemetry_storage.bucket
}

output "event_bus_name" {
  value = aws_cloudwatch_event_bus.netwatch.name
}

output "incident_event_rule_name" {
  value = aws_cloudwatch_event_rule.incident_detected.name
}

output "network_alerts_topic_arn" {
  value = aws_sns_topic.network_alerts.arn
}

output "api_diagnose_url" {
  value = "${aws_apigatewayv2_api.netwatch.api_endpoint}/diagnose"
}

output "telemetry_log_group_name" {
  value = aws_cloudwatch_log_group.telemetry.name
}

output "diagnosis_log_group_name" {
  value = aws_cloudwatch_log_group.diagnosis.name
}
