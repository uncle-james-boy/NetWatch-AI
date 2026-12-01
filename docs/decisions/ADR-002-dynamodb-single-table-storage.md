# ADR-002: Store Incident Metadata in One DynamoDB Table and Raw Telemetry in S3

**Status:** Accepted
**Date:** 2026-12-01

## Context

NetWatch needs to retain incident history while keeping complete telemetry evidence available. Incidents need to be found by device and in a global recent-incidents view. Storing every measurement field in each DynamoDB record would make the index larger and couple the diagnosis schema to the full raw payload.

## Decision

- Use one on-demand DynamoDB table named `netwatch-incidents-dev`.
- Partition items by device (`PK=DEVICE#<device_id>`) and sort incident records by timestamp (`SK=INCIDENT#<timestamp>#<request_id>`).
- Add the `IncidentsByTime` global secondary index with a fixed incident partition (`GSI1PK=INCIDENTS`) and timestamp-based sort key (`GSI1SK=<timestamp>#<device_id>#<request_id>`).
- Store the original telemetry JSON in the existing S3 bucket under `raw-telemetry/`.
- Keep diagnosis metadata and the S3 object key in DynamoDB.
- Give the diagnosis Lambda a separate IAM role with only DynamoDB `PutItem`, S3 `PutObject` under the raw-telemetry prefix, and basic logging permissions.
- Use the `AWS_ENDPOINT_URL` injected by LocalStack inside Lambda containers and pass it explicitly to boto3. Terraform continues using the host endpoint at `http://localhost:4566` and S3 path-style addressing.

## Consequences

- Device history can be queried by the base table key, and a dashboard can query the global incident index.
- Large/raw evidence stays separate from queryable incident metadata.
- DynamoDB items hold a pointer to S3 instead of copying all telemetry fields.
- S3 and DynamoDB writes are not one atomic operation. If the second write fails after the S3 upload, an unreferenced object can remain until later cleanup or retry logic is added.
- `PAY_PER_REQUEST` avoids capacity planning for this small development workload; it does not guarantee zero cost in a real AWS account.
