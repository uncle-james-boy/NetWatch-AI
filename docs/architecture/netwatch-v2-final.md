# NetWatch AI - Final Serverless Architecture

```mermaid
graph TD
    subgraph Client Layer
        A[React Native Mobile App]
    end

    subgraph API Layer
        B[API Gateway / Local Proxy]
    end

    subgraph Compute Layer
        C[Telemetry Lambda - Go]
        D[Diagnosis Lambda - Python]
        E[AI Analyst Lambda - Python]
    end

    subgraph Event Routing
        F[EventBridge Event Bus]
    end

    subgraph Storage and Observability
        G[(DynamoDB Incidents)]
        H[(S3 Raw Telemetry)]
        I[SNS Alerts]
        J[CloudWatch Logs]
    end

    A -->|HTTP POST| B
    B --> C
    C -->|Metrics| D
    D -->|Evidence| H
    D -->|Record| G
    D -->|Incident Detected| F
    F --> E
    F --> I
    E -->|Updates Explanation| G
```