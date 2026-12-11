import json
import os
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import boto3
from boto3.dynamodb.conditions import Attr
from botocore.exceptions import ClientError

TABLE_NAME = os.environ["TABLE_NAME"]
TIMEZONE = ZoneInfo("Asia/Manila")

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)


def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Headers": "Content-Type",
            "Access-Control-Allow-Methods": "POST,OPTIONS",
        },
        "body": json.dumps(body, default=str),
    }


def streak_key(uuid, friend_uuid=None):
    if friend_uuid and str(friend_uuid).strip():
        return f"{uuid}#{str(friend_uuid).strip()}"
    return uuid


def format_streak_payload(item, uuid, friend_uuid=None):
    payload = dict(item)
    payload["uuid"] = uuid
    if friend_uuid:
        payload["friendUuid"] = friend_uuid
    return payload


def apply_freeze(uuid, friend_uuid=None):
    today = datetime.now(TIMEZONE).date()
    missed_date = today - timedelta(days=1)
    expected_last_completed = today - timedelta(days=2)

    key = streak_key(uuid, friend_uuid)
    result = table.get_item(Key={"uuid": key})
    item = result.get("Item")

    if not item:
        return response(404, {
            "message": "No streak record found."
        })

    current_streak = int(item.get("currentStreak", 0))
    freeze_balance = int(item.get("freezeBalance", 0))
    last_completed = item.get("lastCompletedDate")

    if current_streak <= 0:
        return response(400, {
            "message": (
                "Freeze is unavailable until the streak "
                "has been activated."
            )
        })

    if freeze_balance <= 0:
        return response(400, {
            "message": "No streak freezes available."
        })

    if not last_completed:
        return response(400, {
            "message": "There is no active streak to protect."
        })

    if last_completed != expected_last_completed.isoformat():
        return response(400, {
            "message": (
                "Freeze is only applicable when yesterday "
                "was missed and today's completion has not "
                "already been recorded."
            )
        })

    missed_date_str = missed_date.isoformat()
    freeze_history = list(item.get("freezeHistory", []))

    if missed_date_str in freeze_history:
        return response(400, {
            "message": "This missed date has already been frozen."
        })

    freeze_history.append(missed_date_str)
    now_iso = datetime.now(TIMEZONE).isoformat()

    updated_item = {
        **item,
        "uuid": key,
        "ownerUuid": uuid,
        "currentStreak": current_streak,
        "freezeBalance": freeze_balance - 1,
        "lastCompletedDate": missed_date_str,
        "freezeHistory": freeze_history,
        "streakStatus": "active",
        "lastFreezeDate": missed_date_str,
        "updatedAt": now_iso,
    }
    if friend_uuid:
        updated_item["friendUuid"] = friend_uuid

    try:
        balance_condition = (
            Attr("freezeBalance").eq(freeze_balance)
            if "freezeBalance" in item
            else Attr("freezeBalance").not_exists()
        )

        table.put_item(
            Item=updated_item,
            ConditionExpression=(
                Attr("lastCompletedDate").eq(last_completed)
                & balance_condition
            ),
        )

        # Sync the mirrored buddy record so both sides bridge the missed date
        if friend_uuid and str(friend_uuid).strip():
            buddy_uuid_clean = str(friend_uuid).strip()
            buddy_key = streak_key(buddy_uuid_clean, uuid)
            buddy_res = table.get_item(Key={"uuid": buddy_key})
            buddy_item = buddy_res.get("Item")
            if (
                buddy_item
                and buddy_item.get("lastCompletedDate")
                == expected_last_completed.isoformat()
            ):
                buddy_updated = {
                    **buddy_item,
                    "uuid": buddy_key,
                    "ownerUuid": buddy_uuid_clean,
                    "friendUuid": uuid,
                    "currentStreak": current_streak,
                    "lastCompletedDate": missed_date_str,
                    "streakStatus": "active",
                    "updatedAt": now_iso,
                }
                table.put_item(Item=buddy_updated)

    except ClientError as error:
        if error.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return response(409, {
                "message": (
                    "The streak record changed during this request. "
                    "Please refresh and retry."
                )
            })
        raise

    return response(200, {
        "message": "Streak freeze successfully applied.",
        "frozenDate": missed_date_str,
        "streak": format_streak_payload(updated_item, uuid, friend_uuid),
    })


def lambda_handler(event, context):
    try:
        method = event.get("httpMethod", "")
        if not method:
            method = (
                event.get("requestContext", {})
                .get("http", {})
                .get("method", "")
            )

        if method == "OPTIONS":
            return response(200, {"message": "CORS preflight successful."})

        if method != "POST":
            return response(405, {"error": "Method not allowed. Use POST."})

        body = event.get("body") or {}
        if isinstance(body, str):
            body = json.loads(body) if body else {}

        uuid = body.get("uuid")
        friend_uuid = body.get("friendUuid") or body.get("buddyUuid")

        if not uuid:
            return response(400, {"error": "Missing uuid in request body."})

        return apply_freeze(uuid, friend_uuid)

    except Exception as error:
        print("ERROR:", str(error))
        return response(500, {"error": "Internal server error."})