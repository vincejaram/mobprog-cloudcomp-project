
import json
import os
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import boto3

TABLE_NAME = os.environ["TABLE_NAME"]
TIMEZONE = ZoneInfo("Asia/Manila")

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)

def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*"
        },
        "body": json.dumps(body, default=str)
    }

def apply_freeze(uuid):

    today = datetime.now(TIMEZONE).date()
    missed_date = today - timedelta(days=1)

    result = table.get_item(
        Key={"uuid": uuid}
    )

    item = result.get("Item")

    if not item:
        return response(404, {
            "message": "No streak record found."
        })

    current_streak = int(item.get("currentStreak", 0))
    freeze_balance = int(item.get("freezeBalance", 0))
    last_completed = item.get("lastCompletedDate")

    if current_streak <= 0 or not last_completed:
        return response(400, {
            "message": "There is no active streak to protect."
        })

    if freeze_balance <= 0:
        return response(400, {
            "message": "No streak freezes available."
        })

    last_completed_date = date.fromisoformat(last_completed)

    if last_completed_date != missed_date - timedelta(days=1):
        return response(400, {
            "message": "Freeze is not applicable to the missed date."
        })

    freeze_history = item.get("freezeHistory", [])

    missed_date_str = missed_date.isoformat()

    if missed_date_str in freeze_history:
        return response(400, {
            "message": "This missed date has already been frozen."
        })

    freeze_history.append(missed_date_str)

    updated_item = {
        **item,
        "uuid": uuid,
        "currentStreak": current_streak,
        "freezeBalance": freeze_balance - 1,
        "lastCo mpletedDate": today.isoformat(),
        "freezeHistory": freeze_history,
        "streakStatus": "active",
        "lastFreezeDate": missed_date_str,
        "updatedAt": datetime.now(TIMEZONE).isoformat()
    }

    table.put_item(Item=updated_item)

    return response(200, {
        "message": "Streak freeze successfully applied.",
        "frozenDate": missed_date_str,
        "streak": updated_item
    })

def lambda_handler(event, context):

    try:

        body = event.get("body", {})

        if isinstance(body, str):
            body = json.loads(body) if body else {}

        uuid = body.get("uuid")

        if not uuid:
            return response(400, {
                "error": "Missing uuid in request body."
            })

        return apply_freeze(uuid)

    except Exception as e:

        print("ERROR:", str(e))

        return response(500, {
            "error": "Internal server error.",
            "details": str(e)
        })
                                                               