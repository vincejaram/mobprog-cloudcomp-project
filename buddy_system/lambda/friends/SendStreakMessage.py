import json
import uuid
from datetime import datetime, timezone
import boto3

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("buddy_system_streakchats")

headers = {
    "Access-Control-Allow-Headers": "Content-Type,system-id,user-uuid",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "OPTIONS,POST",
}

PROOF_FIELDS = ("proofImageKey", "taskId", "taskCategory", "taskTitle")


def build_pair_chat_id(user_a: str, user_b: str) -> str:
    ordered = sorted([user_a, user_b])
    return f"{ordered[0]}_{ordered[1]}"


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

    sender_uuid = body.get("senderUuid")
    message_text = body.get("messageText")
    chat_id = body.get("chatId")
    buddy_uuid = body.get("buddyUuid")
    message_type = body.get("messageType", "text")
    streak_snapshot = body.get("streakSnapshot", 0)

    if not chat_id and sender_uuid and buddy_uuid:
        chat_id = build_pair_chat_id(sender_uuid, buddy_uuid)

    if not chat_id or not sender_uuid or not message_text:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({
                "message": "senderUuid, messageText, and either chatId or buddyUuid are required"
            }),
        }

    try:
        streak_int = int(streak_snapshot)
    except Exception:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "streakSnapshot must be an integer"}),
        }

    message_id = str(uuid.uuid4())
    created_at = datetime.now(timezone.utc).isoformat()
    message_key = f"{created_at}#{message_id}"

    item = {
        "chatId": chat_id,
        "messageKey": message_key,
        "messageId": message_id,
        "senderUuid": sender_uuid,
        "messageText": str(message_text),
        "messageType": message_type,
        "streakSnapshot": streak_int,
        "createdAt": created_at,
    }

    for field in PROOF_FIELDS:
        val = body.get(field)
        if val is not None and val != "":
            item[field] = str(val)

    try:
        table.put_item(Item=item)
        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({
                "message": "Message sent successfully",
                "chatId": chat_id,
                "data": item,
            }),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }