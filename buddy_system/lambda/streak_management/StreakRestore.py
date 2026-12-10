import json
import os
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import boto3
from boto3.dynamodb.conditions import Attr
from botocore.exceptions import ClientError

TABLE_NAME = os.environ["TABLE_NAME"]
TIMEZONE = ZoneInfo("Asia/Manila")

MAX_FREEZES = 2
MAX_RESTORES = 1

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


def award_milestone_rewards(item, old_streak, new_streak):
    """
    Milestone 1 = Freeze
    Milestone 2 = Restore
    Milestone 3 = Freeze
    Milestone 4 = Restore
    """
    claimed = set(int(x) for x in item.get("rewardMilestones", []))

    old_milestone = old_streak // 7
    new_milestone = new_streak // 7

    for milestone in range(old_milestone + 1, new_milestone + 1):
        if milestone in claimed:
            continue

        if milestone % 2 == 1:
            balance = int(item.get("freezeBalance", 0))
            if balance < MAX_FREEZES:
                item["freezeBalance"] = balance + 1
            reward = "freeze"
        else:
            balance = int(item.get("restoreBalance", 0))
            if balance < MAX_RESTORES:
                item["restoreBalance"] = balance + 1
            reward = "restore"

        claimed.add(milestone)
        print(
            "Milestone processed:",
            milestone,
            "Reward:",
            reward,
            "Inventory:",
            item.get("freezeBalance", 0),
            item.get("restoreBalance", 0),
        )

    item["rewardMilestones"] = sorted(claimed)


def apply_restore(uuid, friend_uuid=None):
    today = datetime.now(TIMEZONE).date()
    missed_date = today - timedelta(days=1)
    expected_last_completed = today - timedelta(days=2)

    today_str = today.isoformat()
    missed_date_str = missed_date.isoformat()
    expected_last_str = expected_last_completed.isoformat()

    key = streak_key(uuid, friend_uuid)
    result = table.get_item(Key={"uuid": key})
    item = result.get("Item")

    if not item:
        return response(404, {
            "message": "No streak record found."
        })

    current_streak = int(item.get("currentStreak", 0))
    restore_balance = int(item.get("restoreBalance", 0))
    last_completed = item.get("lastCompletedDate")

    if restore_balance <= 0:
        return response(400, {
            "message": "No streak restores available."
        })

    broken_streak = int(item.get("brokenStreak", 0))

    if current_streak <= 0 and broken_streak <= 0:
        return response(400, {
            "message": (
                "Restore is unavailable until a streak has "
                "been activated."
            )
        })

    if not last_completed:
        return response(400, {
            "message": "There is no streak available to restore."
        })

    restore_history = list(item.get("restoreHistory", []))
    freeze_history = list(item.get("freezeHistory", []))

    if missed_date_str in restore_history:
        return response(400, {
            "message": "This missed date has already been restored."
        })

    if missed_date_str in freeze_history:
        return response(400, {
            "message": (
                "This missed date was already protected by a freeze."
            )
        })

    broken_date = item.get("brokenDate")
    broken_last_date = item.get("brokenLastCompletedDate")

    if (
        broken_date == missed_date_str
        and broken_last_date == expected_last_str
        and last_completed == today_str
        and broken_streak > 0
    ):
        old_streak = broken_streak
        new_streak = broken_streak + 2
        new_last_completed = today_str
    elif (
        last_completed == expected_last_str
        and current_streak > 0
    ):
        old_streak = current_streak
        new_streak = current_streak + 1
        new_last_completed = missed_date_str
    else:
        return response(400, {
            "message": (
                "Restore is only applicable to the immediately "
                "preceding missed day of an active or recently "
                "broken streak."
            )
        })

    updated_history = list(restore_history)
    updated_history.append(missed_date_str)

    updated_item = {
        **item,
        "uuid": key,
        "ownerUuid": uuid,
        "currentStreak": new_streak,
        "longestStreak": max(
            int(item.get("longestStreak", 0)),
            new_streak,
        ),
        "restoreBalance": restore_balance - 1,
        "lastCompletedDate": new_last_completed,
        "restoreHistory": updated_history,
        "streakStatus": "active",
        "qualificationStreak": 3,
        "lastRestoreDate": missed_date_str,
        "updatedAt": datetime.now(TIMEZONE).isoformat(),
    }
    if friend_uuid:
        updated_item["friendUuid"] = friend_uuid

    award_milestone_rewards(
        updated_item,
        old_streak,
        new_streak,
    )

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
            ),
        )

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
        "message": "Streak restore successfully applied.",
        "restoredDate": missed_date_str,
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

        return apply_restore(uuid, friend_uuid)

    except Exception as error:
        print("ERROR:", str(error))
        return response(500, {"error": "Internal server error."})