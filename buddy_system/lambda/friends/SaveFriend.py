import json
from datetime import datetime, timezone
import boto3

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("buddy_system_friends")

headers = {
    "Access-Control-Allow-Headers": "Content-Type,system-id,user-uuid",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "OPTIONS,POST,PUT",
}

def lambda_handler(event, context):
    if event.get("httpMethod") == "OPTIONS":
        return {"statusCode": 200, "headers": headers, "body": json.dumps({"message": "OK"})}

    try:
        body = json.loads(event.get("body") or "{}")
    except Exception:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Invalid JSON body"}),
        }

    user_uuid = body.get("userUuid")
    friend_uuid = body.get("friendUuid")
    friend_username = body.get("friendUsername", "")
    status = body.get("status", "accepted")
    streak_count = body.get("streakCount", 0)
    bidirectional = bool(body.get("bidirectional", False))

    if not user_uuid or not friend_uuid:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "userUuid and friendUuid are required"}),
        }

    if user_uuid == friend_uuid:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Cannot add yourself as a friend"}),
        }

    try:
        streak_int = int(streak_count)
    except Exception:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "streakCount must be an integer"}),
        }

    now_iso = datetime.now(timezone.utc).isoformat()

    item = {
        "userUuid": user_uuid,
        "friendUuid": friend_uuid,
        "friendUsername": friend_username,
        "status": status,
        "streakCount": streak_int,
        "createdAt": body.get("createdAt") or now_iso,
    }

    try:
        table.put_item(Item=item)

        if bidirectional:
            mirror_item = {
                "userUuid": friend_uuid,
                "friendUuid": user_uuid,
                "friendUsername": body.get("currentUsername", ""),
                "status": status,
                "streakCount": streak_int,
                "createdAt": now_iso,
            }
            table.put_item(Item=mirror_item)

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"message": "Friend saved successfully", "data": item}),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }