# ADR-003: Serverless Cost Optimization and Least Privilege Security

## Status
Accepted

## Context
Cloud infrastructure can easily incur runaway costs or suffer security breaches if permissions are too broad.

## Decision
1. Cost: We utilized AWS Lambda and API Gateway, which operate on a strict pay-per-request model. By decoupling the AI Analyst via EventBridge, heavy AI processing only occurs when an actual incident is detected, keeping idle costs near zero.
2. Security: We enforced the Principle of Least Privilege via IAM. The Telemetry Lambda has no database access. The Diagnosis Lambda has write-only access to S3 and DynamoDB. The AI Analyst has update-only access to DynamoDB. No single function has administrative privileges.

## Consequences
- The infrastructure is virtually free to operate under normal loads (fits within AWS Free Tier allowances).
- If a single Lambda function is compromised, the blast radius is strictly contained to that function's IAM role permissions.