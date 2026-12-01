# NetWatch V1 Serverless Architecture Flow

## The Request Lifecycle

1. **Client (Mobile App)**
   - User triggers a network diagnostic.
   - Sends an HTTPS POST request to the cloud.

2. **API Gateway (The Front Door)**
   - Receives the public internet traffic.
   - Validates the request format.
   - Routes the payload to the Telemetry Lambda.

3. **Telemetry Lambda (Go)**
   - Accepts a list of HTTP URLs and probes them concurrently with Goroutines.
   - Returns HTTP status, elapsed time, and any request error as JSON.
   - In LocalStack this measures connectivity from the Lambda container, not from the user's phone or home router.

4. **Diagnosis Lambda (Python)**
   - Accepts gateway and external-path measurements as JSON.
   - Applies deterministic threshold rules.
   - Classifies the incident (e.g., LOCAL_WIFI_DEGRADATION).

Phase 6 deploys these functions independently. API Gateway or a separate orchestration step will connect them in a later phase; the current Go HTTP measurements do not yet produce all four gateway/external fields expected by the diagnosis rules.

5. **DynamoDB (Storage)**
   - Saves compact incident records with a device partition key and time-ordered sort key.
   - A secondary index supports a newest-incidents view across devices.

6. **S3 (Raw Evidence)**
   - Stores the original telemetry JSON payload.
   - DynamoDB keeps the S3 object key so the compact incident record can point back to its raw evidence.

## Phase 7 Storage Shape

| Record | Partition key (`PK`) | Sort key (`SK`) | Purpose |
| --- | --- | --- | --- |
| Incident | `DEVICE#<device_id>` | `INCIDENT#<timestamp>#<request_id>` | Fetch one device's incident history in time order |
| Global index | `INCIDENTS` | `<timestamp>#<device_id>#<request_id>` | Fetch incidents across devices in time order |

The diagnosis Lambda writes the raw payload to S3, then writes the diagnosis and S3 key to DynamoDB. These are two separate services, so a failure between writes can leave an unreferenced S3 object; a later phase can add retry and cleanup behavior.

## Why Serverless?
- **Cost:** We only pay when a user actively runs a diagnostic (Free Tier friendly).
- **Scaling:** If 1,000 users run tests at once, AWS automatically spins up 1,000 Lambda instances.
- **Maintenance:** AWS manages the underlying OS and hardware patches.
