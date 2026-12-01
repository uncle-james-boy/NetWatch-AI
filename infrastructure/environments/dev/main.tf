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

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "diagnosis_logs" {
  role       = aws_iam_role.diagnosis_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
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
    }
  }
}

output "telemetry_lambda_name" {
  value = aws_lambda_function.telemetry.function_name
}

output "diagnosis_lambda_name" {
  value = aws_lambda_function.diagnosis.function_name
}

output "incidents_table_name" {
  value = aws_dynamodb_table.incidents.name
}

output "telemetry_bucket_name" {
  value = aws_s3_bucket.telemetry_storage.bucket
}
