# INC-0003: LocalStack IAM Service Disabled During Lambda Deployment

**Date:** 2026-10-20
**Severity:** Medium (Blocked Phase 6 deployment)
**Status:** Configuration mitigated; Terraform deployment pending

## Symptoms

Terraform could create the S3 bucket but failed while creating the Lambda execution role. LocalStack returned HTTP 501 with `Service 'iam' is not enabled`.

## Root Cause Analysis

The Terraform provider correctly sent IAM requests to LocalStack, but the Docker Compose `SERVICES` list did not start the IAM emulator. Pointing an endpoint at LocalStack does not enable that service; the service must also be included in LocalStack's startup configuration.

## Resolution

Added `iam` and `logs` to the LocalStack `SERVICES` list. IAM is needed for the Lambda execution role, and Logs is needed for function output. Enabled LocalStack persistence so resources survive container recreation, then rerun Terraform apply.

During troubleshooting, recreating LocalStack without persistence cleared its in-memory S3 bucket. The next Terraform plan correctly proposed creating that bucket again; enabling persistence prevents the same surprise during future container updates.
