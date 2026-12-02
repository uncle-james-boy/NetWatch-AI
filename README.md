# NetWatch AI 🌐🔍
**A Serverless Network Observability & Incident-Diagnosis Platform**

NetWatch AI determines whether connectivity problems originate from the local Wi-Fi network, the gateway, the ISP path, or external services. It uses a distributed, event-driven architecture to isolate network faults and leverages AI to translate technical telemetry into plain-English explanations.

## 🏗️ Architecture Overview
*(Powered by Mermaid.js)*

```mermaid
graph TD
    subgraph Client["Client Layer"]
        A["Mobile App / Local Agent"]
    end

    subgraph Backend["Serverless Backend (AWS / LocalStack)"]
        B["API Gateway"]
        C["Telemetry Lambda (Go)"]
        D["Diagnosis Lambda (Python)"]
        E["AI Analyst Lambda (Python)"]
        F["EventBridge Bus"]
        G[("DynamoDB")]
        H[("S3 Storage")]
    end

    A -->|HTTP| B
    B --> C
    C -->|Metrics| D
    D -->|Evidence| H
    D -->|Record| G
    D -->|Incident Detected| F
    F --> E
    E -->|Updates Explanation| G