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
    current_username = body.get("currentUsername", "")
    action = (body.get("action") or "").strip().lower()
    raw_status = (body.get("status") or "").strip().lower()
    streak_count = body.get("streakCount", 0)
    bidirectional = body.get("bidirectional")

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

    if action == "accept" or raw_status == "accepted":
        sender_status = "accepted"
        receiver_status = "accepted"
        should_update_both = True if bidirectional is None else bool(bidirectional)
    elif action in ["request", "requested", "pending"] or raw_status in [
        "pending",
        "pending_sent",
        "requested",
    ]:
        sender_status = "pending_sent"
        receiver_status = "pending_received"
        should_update_both = True if bidirectional is None else bool(bidirectional)
    else:
        sender_status = raw_status or "pending_sent"
        receiver_status = "pending_received" if sender_status == "pending_sent" else sender_status
        should_update_both = bool(bidirectional)

    try:
        existing_sender = table.get_item(
            Key={"userUuid": user_uuid, "friendUuid": friend_uuid}
        ).get("Item", {})
        existing_receiver = table.get_item(
            Key={"userUuid": friend_uuid, "friendUuid": user_uuid}
        ).get("Item", {})

        final_friend_username = friend_username or existing_sender.get("friendUsername", "")
        final_current_username = current_username or existing_receiver.get("friendUsername", "")
        final_created_at = body.get("createdAt") or existing_sender.get("createdAt") or now_iso
        final_streak = (
            streak_int
            if "streakCount" in body
            else int(existing_sender.get("streakCount", 0))
        )

        item = {
            "userUuid": user_uuid,
            "friendUuid": friend_uuid,
            "friendUsername": final_friend_username,
            "status": sender_status,
            "streakCount": final_streak,
            "createdAt": final_created_at,
            "updatedAt": now_iso,
        }

        table.put_item(Item=item)

        if should_update_both:
            mirror_item = {
                "userUuid": friend_uuid,
                "friendUuid": user_uuid,
                "friendUsername": final_current_username,
                "status": receiver_status,
                "streakCount": final_streak,
                "createdAt": existing_receiver.get("createdAt") or final_created_at,
                "updatedAt": now_iso,
            }
            table.put_item(Item=mirror_item)

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({
                "message": "Friend status updated successfully",
                "data": item,
            }),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }