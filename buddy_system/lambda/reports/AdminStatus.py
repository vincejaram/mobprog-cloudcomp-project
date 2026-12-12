
import json
import logging
import os
import uuid
from datetime import datetime, timezone

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(os.environ["TABLE_NAME"])

ALLOWED = {"Pending", "In Progress", "Resolved"}


def lambda_handler(event, context):

    report_id = event.get("reportId")
    status = event.get("status")

    if not isinstance(report_id, str) or not isinstance(status, str):
        return {
            "ok": False,
            "message": "reportId and status are required"
        }

    try:
        uuid.UUID(report_id)
    except ValueError:
        return {
            "ok": False,
            "message": "Invalid reportId"
        }

    if status not in ALLOWED:
        return {
            "ok": False,
            "message": "Status must be Pending, In Progress, or Resolved"
        }

    now = datetime.now(timezone.utc).isoformat()

    try:
        result = table.update_item(
            Key={
                "reportId": report_id
            },
            UpdateExpression=(
                "SET #status = :newStatus, "
                "updatedAt = :updatedAt"
            ),
            ConditionExpression="attribute_exists(reportId)",
            ExpressionAttributeNames={
                "#status": "status"
            },
            ExpressionAttributeValues={
                ":newStatus": status,
                ":updatedAt": now
            },
            ReturnValues="UPDATED_NEW"
        )

    except ClientError as exc:

        error_code = exc.response.get(
            "Error", {}
        ).get("Code")

        if error_code == "ConditionalCheckFailedException":
            return {
                "ok": False,
                "message": "Report not found"
            }

        logger.exception("IssueStatusUpdateError")
        raise

    logger.info(
        "IssueStatusUpdated reportId=%s status=%s",
        report_id,
        status
    )

    return {
        "ok": True,
        "reportId": report_id,
        **result.get("Attributes", {})
    }
