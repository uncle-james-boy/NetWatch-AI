"""Deterministic diagnosis Lambda with LocalStack-backed persistence."""

import json
import os
from datetime import datetime, timezone
from decimal import Decimal
from urllib.parse import quote

import boto3


REQUIRED_METRICS = (
    "gateway_latency_ms",
    "gateway_packet_loss",
    "external_latency_ms",
    "external_packet_loss",
)


def diagnose(metrics):
    """Apply stable thresholds before saving the result."""
    missing = [field for field in REQUIRED_METRICS if field not in metrics]
    if missing:
        raise ValueError(f"Missing telemetry fields: {', '.join(missing)}")

    gateway_latency = float(metrics["gateway_latency_ms"])
    gateway_loss = float(metrics["gateway_packet_loss"])
    external_latency = float(metrics["external_latency_ms"])
    external_loss = float(metrics["external_packet_loss"])

    if gateway_latency > 100 or gateway_loss > 5.0:
        return {
            "category": "LOCAL_NETWORK_DEGRADATION",
            "severity": "HIGH",
            "confidence": 0.95,
            "reason": "Gateway latency or packet loss exceeds acceptable thresholds.",
        }

    if external_latency > 150 or external_loss > 5.0:
        return {
            "category": "ISP_OR_EXTERNAL_DEGRADATION",
            "severity": "MEDIUM",
            "confidence": 0.90,
            "reason": "Local network is healthy, but external routing is failing.",
        }

    return {
        "category": "HEALTHY",
        "severity": "NONE",
        "confidence": 1.0,
        "reason": "All network metrics are within normal baselines.",
    }


def lambda_handler(event, context):
    """Diagnose one measurement set, store raw input in S3, and index it in DynamoDB."""
    if not isinstance(event, dict):
        raise ValueError("The Lambda event must be a JSON object")

    diagnosis = diagnose(event)
    device_id = str(event.get("device_id", "local-device"))
    if not device_id or len(device_id) > 128:
        raise ValueError("device_id must contain between 1 and 128 characters")

    observed_at = event.get("timestamp") or datetime.now(timezone.utc).isoformat()
    try:
        parsed_timestamp = datetime.fromisoformat(observed_at.replace("Z", "+00:00"))
    except (AttributeError, ValueError) as error:
        raise ValueError("timestamp must be an ISO 8601 timestamp") from error
    if parsed_timestamp.tzinfo is None:
        raise ValueError("timestamp must include a timezone")
    observed_at = parsed_timestamp.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")

    # LocalStack injects this URL into Lambda containers. Passing it explicitly
    # keeps boto3 pointed at the local emulator instead of real AWS.
    endpoint_url = os.environ.get("AWS_ENDPOINT_URL")
    if not endpoint_url:
        raise RuntimeError("LocalStack did not provide AWS_ENDPOINT_URL")

    table_name = os.environ["INCIDENTS_TABLE"]
    bucket_name = os.environ["TELEMETRY_BUCKET"]
    request_id = getattr(context, "aws_request_id", "manual")
    encoded_device_id = quote(device_id, safe="-_.")
    timestamp_key = observed_at.replace(":", "-")
    raw_key = f"raw-telemetry/{encoded_device_id}/{timestamp_key}-{request_id}.json"
    incident_id = f"INCIDENT#{observed_at}#{request_id}"

    s3 = boto3.client("s3", endpoint_url=endpoint_url)
    s3.put_object(
        Bucket=bucket_name,
        Key=raw_key,
        Body=json.dumps(event, separators=(",", ":")).encode("utf-8"),
        ContentType="application/json",
    )

    dynamodb = boto3.resource("dynamodb", endpoint_url=endpoint_url)
    table = dynamodb.Table(table_name)
    table.put_item(
        Item={
            "PK": f"DEVICE#{device_id}",
            "SK": incident_id,
            "GSI1PK": "INCIDENTS",
            "GSI1SK": f"{observed_at}#{device_id}#{request_id}",
            "entity_type": "INCIDENT",
            "device_id": device_id,
            "timestamp": observed_at,
            "category": diagnosis["category"],
            "severity": diagnosis["severity"],
            # DynamoDB's Python serializer expects Decimal, not float.
            "confidence": Decimal(str(diagnosis["confidence"])),
            "reason": diagnosis["reason"],
            "raw_telemetry_key": raw_key,
        }
    )

    event_id = None
    if diagnosis["category"] != "HEALTHY":
        event_detail = {
            "incident_id": incident_id,
            "device_id": device_id,
            "timestamp": observed_at,
            "category": diagnosis["category"],
            "severity": diagnosis["severity"],
            "confidence": diagnosis["confidence"],
            "reason": diagnosis["reason"],
            "raw_telemetry_key": raw_key,
        }
        event_response = boto3.client("events", endpoint_url=endpoint_url).put_events(
            Entries=[
                {
                    "EventBusName": os.environ["EVENT_BUS_NAME"],
                    "Source": "netwatch.diagnosis",
                    "DetailType": "IncidentDetected",
                    "Time": parsed_timestamp.astimezone(timezone.utc),
                    "Detail": json.dumps(event_detail, separators=(",", ":")),
                }
            ]
        )
        if event_response.get("FailedEntryCount", 0) != 0:
            raise RuntimeError(f"EventBridge rejected the incident event: {event_response['Entries']}")
        event_id = event_response["Entries"][0].get("EventId")

    return {
        **diagnosis,
        "device_id": device_id,
        "timestamp": observed_at,
        "raw_telemetry_key": raw_key,
        "stored": True,
        "event_id": event_id,
    }
