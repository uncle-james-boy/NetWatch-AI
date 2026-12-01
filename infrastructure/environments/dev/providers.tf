terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }
}

provider "aws" {
  region     = "us-east-1"
  access_key = "test"
  secret_key = "test"

  # THE MAGIC: Tell Terraform to talk to LocalStack, not real AWS
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  # FORCE PATH-STYLE FOR LOCALSTACK
  s3_use_path_style = true

  endpoints {
    s3           = "http://localhost:4566"
    lambda       = "http://localhost:4566"
    apigateway   = "http://localhost:4566"
    dynamodb     = "http://localhost:4566"
    sns          = "http://localhost:4566"
    iam          = "http://localhost:4566"
    logs         = "http://localhost:4566"
    events       = "http://localhost:4566"
    apigatewayv2 = "http://localhost:4566"
  }
}
