# NetWatch AI 🌐🔍

**NetWatch AI** is a serverless network observability and incident-diagnosis platform. It determines whether connectivity problems originate from the local Wi-Fi network, the gateway, the ISP path, or external services.

## 🚧 Current Status
**Phase 7 complete:** Terraform provisions a DynamoDB incident table and S3 raw-telemetry storage in LocalStack. The diagnosis Lambda is configured to store compact incident metadata in DynamoDB and the original telemetry payload in S3.
