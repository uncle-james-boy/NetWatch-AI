"""Turn a detected incident into a plain-language explanation."""

import os

import boto3


EXPLANATIONS = {
    "LOCAL_NETWORK_DEGRADATION": (
        "The connection to the local gateway is slow or losing packets. "
        "The router, Wi-Fi signal, or another device on the local network may be overloaded."
    ),
    "ISP_OR_EXTERNAL_DEGRADATION": (
        "The local gateway looks healthy, but traffic beyond it is slow or losing packets. "
        "The issue may be with the internet provider or an external network path."
    ),
}


def lambda_handler(event, context):
    """Read the EventBridge incident and add its explanation to DynamoDB."""
    detail = event.get("detail", {})
    device_id = detail.get("device_id")
    incident_id = detail.get("incident_id")
    category = detail.get("category", "UNKNOWN")

    if not device_id or not incident_id:
        raise ValueError("Event detail must include device_id and incident_id")

    explanation = EXPLANATIONS.get(
        category,
        f"An incident was detected with category {category}. Review its telemetry and diagnosis details.",
    )

    endpoint_url = os.environ.get("AWS_ENDPOINT_URL")
    if not endpoint_url:
        raise RuntimeError("LocalStack did not provide AWS_ENDPOINT_URL")

    table = boto3.resource("dynamodb", endpoint_url=endpoint_url).Table(
        os.environ["INCIDENTS_TABLE"]
    )
    table.update_item(
        Key={"PK": f"DEVICE#{device_id}", "SK": incident_id},
        UpdateExpression="SET ai_explanation = :explanation",
        ExpressionAttributeValues={":explanation": explanation},
        ConditionExpression="attribute_exists(PK)",
    )

    return {"incident_id": incident_id, "ai_explanation": explanation}
