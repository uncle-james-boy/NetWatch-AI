# Phase 6: Modular Lambda Architecture

## What did I build?

Two Lambda functions prepared for independent deployment: a Go HTTP telemetry probe and a Python deterministic diagnosis function. Terraform owns their packages, configuration, and shared execution role.

## Why separate them?

The probe gathers observations; the diagnosis function interprets measurements. Keeping those jobs separate makes each part easier to change, explain, and invoke independently.

## How does it work?

Terraform uploads a Go Linux `bootstrap` executable using Lambda's `provided.al2023` custom runtime and uploads the Python handler using `python3.12`. The Go handler accepts a JSON `targets` list, probes up to ten URLs concurrently, and returns structured results. The Python handler accepts the four measurement fields used by the existing rules and returns a category, severity, confidence, and reason.

## What is the LocalStack boundary?

The Go function runs in a Lambda container hosted by LocalStack. Its HTTP requests begin from that container, so it cannot observe the student's laptop Wi-Fi or home gateway. A future client or local agent must gather those measurements and pass them to the cloud functions.

## STAR interview outline

- **Situation:** Network issues can come from different parts of the path, and one large function would mix measurement with interpretation.
- **Task:** Create a small backend foundation whose pieces have clear responsibilities and can be deployed locally without a paid AWS account.
- **Action:** I packaged a Go probe and Python rules engine as separate Lambda functions and defined their runtime, IAM role, and logging permissions in Terraform for LocalStack.
- **Result:** The code and Terraform plan define two independently addressable serverless components. The deployment is still pending because the local Terraform state file became locked after a failed apply. The functions are not connected by an API or orchestration layer, and cloud-side probes do not represent client Wi-Fi measurements.

## What remains to learn

Build Lambda artifacts, start LocalStack with Docker socket access, apply Terraform, then invoke each function with its expected JSON. The diagnosis event should include `gateway_latency_ms`, `gateway_packet_loss`, `external_latency_ms`, and `external_packet_loss`.
