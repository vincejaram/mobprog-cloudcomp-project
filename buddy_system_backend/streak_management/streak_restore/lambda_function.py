import json
import os
from datetime import date, datetime, timedelta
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
            "Access-Control-Allow-Methods": "POST,OPTIONS"
        },
        "body": json.dumps(body, default=str)
    }


def award_milestone_rewards(item, old_streak, new_streak):
    old_milestones = old_streak // 7
    new_milestones = new_streak // 7

    if new_milestones > old_milestones:
        item["freezeBalance"] = min(
            1, int(item.get("freezeBalance", 1)) + 1
        )
        item["restoreBalance"] = min(
            1, int(item.get("restoreBalance", 1)) + 1
        )


def apply_restore(uuid):
    today = datetime.now(TIMEZONE).date()
    missed_date = today - timedelta(days=1)
    expected_last_completed = today - timedelta(days=2)

    result = table.get_item(Key={"uuid": uuid})
    item = result.get("Item")

    if not item:
        return response(404, {
            "message": "No streak record found."
        })

    restore_balance = int(item.get("restoreBalance", 1))
    last_completed = item.get("lastCompletedDate")

    if restore_balance <= 0:
        return response(400, {
            "message": "No streak restores available."
        })

    if not last_completed:
        return response(400, {
            "message": "There is no streak available to restore."
        })

    missed_date_str = missed_date.isoformat()
    expected_last_str = expected_last_completed.isoformat()
    restore_history = item.get("restoreHistory", [])
    freeze_history = item.get("freezeHistory", [])

    if missed_date_str in restore_history:
        return response(400, {
            "message": "This missed date has already been restored."
        })

    if missed_date_str in freeze_history:
        return response(400, {
            "message": "This missed date was already protected by a freeze."
        })

    # Case 1: Counter already reset the streak after today's completion.
    broken_date = item.get("brokenDate")
    broken_last_date = item.get("brokenLastCompletedDate")
    broken_streak = int(item.get("brokenStreak", 0))

    if (
        broken_date == missed_date_str
        and broken_last_date == expected_last_str
        and last_completed == today.isoformat()
        and broken_streak > 0
    ):
        old_streak = broken_streak
        new_streak = broken_streak + 2
        new_last_completed = today.isoformat()

    # Case 2: The streak has not yet been reset by today's completion.
    elif last_completed == expected_last_str:
        old_streak = int(item.get("currentStreak", 0))

        if old_streak <= 0:
            return response(400, {
                "message": "There is no streak available to restore."
            })

        new_streak = old_streak + 1
        new_last_completed = missed_date_str

    else:
        return response(400, {
            "message": "Restore is only applicable to a streak with yesterday as its single missed day."
        })

    updated_history = list(restore_history)
    updated_history.append(missed_date_str)

    updated_item = {
        **item,
        "uuid": uuid,
        "currentStreak": new_streak,
        "longestStreak": max(
            int(item.get("longestStreak", 0)),
            new_streak
        ),
        "restoreBalance": restore_balance - 1,
        "lastCompletedDate": new_last_completed,
        "restoreHistory": updated_history,
        "streakStatus": "active",
        "lastRestoreDate": missed_date_str,
        "updatedAt": datetime.now(TIMEZONE).isoformat()
    }

    award_milestone_rewards(updated_item, old_streak, new_streak)

    # Remove the saved broken-streak snapshot after successful recovery.
    updated_item.pop("brokenStreak", None)
    updated_item.pop("brokenLastCompletedDate", None)
    updated_item.pop("brokenDate", None)

    try:
        balance_condition = (
            Attr("restoreBalance").eq(restore_balance)
            if "restoreBalance" in item
            else Attr("restoreBalance").not_exists()
        )

        table.put_item(
            Item=updated_item,
            ConditionExpression=(
                Attr("lastCompletedDate").eq(last_completed)
                & balance_condition
            )
        )

    except ClientError as error:
        if error.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return response(409, {
                "message": "The streak record changed during this request. Please refresh and retry."
            })
        raise

    return response(200, {
        "message": "Streak restore successfully applied.",
        "restoredDate": missed_date_str,
        "streak": updated_item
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
            return response(200, {
                "message": "CORS preflight successful."
            })

        body = event.get("body") or {}

        if isinstance(body, str):
            body = json.loads(body) if body else {}

        uuid = body.get("uuid")

        if not uuid:
            return response(400, {
                "error": "Missing uuid in request body."
            })

        return apply_restore(uuid)

    except Exception as error:
        print("ERROR:", str(error))
        return response(500, {
            "error": "Internal server error."
        })
