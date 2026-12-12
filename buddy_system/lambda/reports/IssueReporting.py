
import base64
import binascii
import hashlib
import json
import logging
import os
import uuid
from datetime import datetime, timezone

import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError


logger = logging.getLogger()
logger.setLevel(logging.INFO)

table = boto3.resource("dynamodb").Table(
    os.environ["TABLE_NAME"]
)

CATEGORIES = {
    "login",
    "tasks",
    "streaks",
    "friends",
    "proof",
    "other",
}

SEVERITIES = {"Low", "Medium", "High"}

PLATFORMS = {
    "Android",
    "iOS",
    "Web",
    "Windows",
    "Other",
}

def response(status, payload):
    return {
        "statusCode": status,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "POST,GET,OPTIONS",
            "Access-Control-Allow-Headers": (
                "Content-Type,Authorization"
            ),
        },
        "body": json.dumps(payload),
    }

def read_json_body(event):
    raw = event.get("body") or ""

    if not isinstance(raw, str):
        raise ValueError("Invalid request body")

    if event.get("isBase64Encoded"):
        try:
            raw = base64.b64decode(
                raw,
                validate=True,
            ).decode("utf-8")
        except (
            ValueError,
            UnicodeError,
            binascii.Error,
        ) as exc:
            raise ValueError(
                "Invalid encoded body"
            ) from exc

    if len(raw.encode("utf-8")) > 8192:
        raise ValueError(
            "Request body is too large"
        )

    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise ValueError(
            "Invalid JSON"
        ) from exc

    if not isinstance(parsed, dict):
        raise ValueError(
            "Expected a JSON object"
        )

    return parsed

def valid_submission_id(value):
    if not isinstance(value, str):
        return None

    try:
        parsed = uuid.UUID(value)
    except (ValueError, AttributeError):
        return None

    if parsed.version != 4:
        return None

    if str(parsed) != value.lower():
        return None

    return str(parsed)

def submit_issue(event, verified_user_id):
    try:
        body = read_json_body(event)
    except ValueError as exc:
        return response(
            400,
            {"message": str(exc)},
        )

    user_id = (
        verified_user_id
        or body.get("userId")
    )

    category = body.get("category")
    title = body.get("title")
    description = body.get("description")

    severity = body.get(
        "severity",
        "Medium",
    )

    platform = body.get(
        "platform",
        "Other",
    )

    app_version = body.get(
        "appVersion",
        "unknown",
    )

    if (
        not isinstance(user_id, str)
        or not (1 <= len(user_id.strip()) <= 128)
    ):
        return response(
            400,
            {"message": "Valid userId is required"},
        )

    if (
        not isinstance(category, str)
        or category not in CATEGORIES
    ):
        return response(
            400,
            {"message": "Invalid issue category"},
        )

    if (
        not isinstance(title, str)
        or not (3 <= len(title.strip()) <= 120)
    ):
        return response(
            400,
            {"message": "Title must be 3-120 characters"},
        )

    if (
        not isinstance(description, str)
        or not (10 <= len(description.strip()) <= 2000)
    ):
        return response(
            400,
            {
                "message":
                "Description must be 10-2000 characters"
            },
        )

    if (
        not isinstance(severity, str)
        or severity not in SEVERITIES
    ):
        return response(
            400,
            {
                "message":
                "Severity must be Low, Medium, or High"
            },
        )

    if (
        not isinstance(platform, str)
        or platform not in PLATFORMS
    ):
        return response(
            400,
            {"message": "Invalid platform"},
        )

    if (
        not isinstance(app_version, str)
        or not (
            1 <= len(app_version.strip()) <= 40
        )
    ):
        return response(
            400,
            {"message": "Invalid appVersion"},
        )

    request_id = body.get("submissionId")

    if request_id is not None:
        report_id = valid_submission_id(
            request_id
        )

        if report_id is None:
            return response(
                400,
                {
                    "message":
                    "submissionId must be a UUID v4"
                },
            )
    else:
        report_id = str(uuid.uuid4())

    normalized = {
        "userId": user_id.strip(),
        "category": category,
        "title": title.strip(),
        "description": description.strip(),
        "severity": severity,
        "platform": platform,
        "appVersion": app_version.strip(),
    }

    fingerprint = hashlib.sha256(
        json.dumps(
            normalized,
            sort_keys=True,
            separators=(",", ":"),
        ).encode("utf-8")
    ).hexdigest()

    item = {
        "reportId": report_id,
        **normalized,
        "status": "Pending",
        "createdAt": datetime.now(
            timezone.utc
        ).isoformat(),
        "requestFingerprint": fingerprint,
    }

    try:
        table.put_item(
            Item=item,
            ConditionExpression=(
                "attribute_not_exists(reportId)"
            ),
        )

    except ClientError as exc:
        error_code = exc.response.get(
            "Error", {}
        ).get("Code")

        if (
            error_code
            != "ConditionalCheckFailedException"
        ):
            raise

        existing = table.get_item(
            Key={"reportId": report_id},
            ConsistentRead=True,
        ).get("Item", {})

        if (
            existing.get("requestFingerprint")
            == fingerprint
            and existing.get("userId")
            == normalized["userId"]
        ):
            logger.info(
                "IssueReportDuplicate reportId=%s",
                report_id,
            )

            return response(
                200,
                {
                    "message":
                    "This issue was already submitted",
                    "issue": {
                        "reportId": report_id
                    },
                },
            )

        return response(
            409,
            {
                "message":
                "Submission ID was already used for another report"
            },
        )

    logger.info(
        "IssueReportSubmitted reportId=%s severity=%s platform=%s",
        report_id,
        severity,
        platform,
    )

    return response(
        201,
        {
            "message": "Issue submitted successfully",
            "issue": item,
        },
    )

def list_issues(verified_user_id):
    if not verified_user_id:
        return response(
            401,
            {
                "message":
                "Authentication required to view reports"
            },
        )

    result = table.query(
        IndexName="userId-createdAt-index",
        KeyConditionExpression=Key(
            "userId"
        ).eq(verified_user_id),
        ScanIndexForward=False,
        Limit=25,
    )

    return response(
        200,
        {
            "issues": result.get(
                "Items", []
            )
        },
    )

def lambda_handler(event, context):
    try:
        request_context = (
            event.get("requestContext") or {}
        )

        method = (
            (
                request_context.get("http") or {}
            ).get("method")
            or event.get("httpMethod")
        )

        authorizer = (
            request_context.get("authorizer") or {}
        )

        claims = (
            (
                authorizer.get("jwt") or {}
            ).get("claims")
            or authorizer.get("claims")
            or {}
        )

        verified_user_id = claims.get("sub")

        if method == "OPTIONS":
            return {
                "statusCode": 204,
                "headers": {
                    "Access-Control-Allow-Origin": "*",
                    "Access-Control-Allow-Methods":
                        "POST,GET,OPTIONS",
                    "Access-Control-Allow-Headers":
                        "Content-Type,Authorization",
                },
                "body": "",
            }

        if method == "POST":
            return submit_issue(
                event,
                verified_user_id,
            )

        if method == "GET":
            return list_issues(
                verified_user_id
            )

        return response(
            405,
            {
                "message":
                "Method not allowed"
            },
        )

    except Exception:
        logger.exception(
            "IssueReportingError"
        )

        return response(
            500,
            {
                "message":
                "Internal server error"
            },
        )
