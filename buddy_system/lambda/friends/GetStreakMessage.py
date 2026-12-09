import json
import boto3
from boto3.dynamodb.conditions import Key

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("buddy_system_streakchats")

headers = {
    "Access-Control-Allow-Headers": "Content-Type,system-id,user-uuid",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "OPTIONS,GET",
}


def build_pair_chat_id(user_a: str, user_b: str) -> str:
    ordered = sorted([user_a, user_b])
    return f"{ordered[0]}_{ordered[1]}"


def lambda_handler(event, context):
    if event.get("httpMethod") == "OPTIONS":
        return {"statusCode": 200, "headers": headers, "body": json.dumps({"message": "OK"})}

    params = event.get("queryStringParameters") or {}
    chat_id = params.get("chatId")
    user_uuid = params.get("userUuid")
    buddy_uuid = params.get("buddyUuid")
    limit_param = params.get("limit", "50")

    if not chat_id and user_uuid and buddy_uuid:
        chat_id = build_pair_chat_id(user_uuid, buddy_uuid)

    if not chat_id:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({
                "message": "chatId (or both userUuid and buddyUuid) is required"
            }),
        }

    try:
        limit_val = max(1, min(int(limit_param), 200))
    except Exception:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "limit must be an integer"}),
        }

    try:
        response = table.query(
            KeyConditionExpression=Key("chatId").eq(chat_id),
            ScanIndexForward=True,
            Limit=limit_val,
        )

        messages = []
        for item in response.get("Items", []):
            messages.append({
                "chatId": item.get("chatId"),
                "messageId": item.get("messageId"),
                "senderUuid": item.get("senderUuid"),
                "messageText": item.get("messageText", ""),
                "messageType": item.get("messageType", "text"),
                "streakSnapshot": int(item.get("streakSnapshot", 0)),
                "createdAt": item.get("createdAt", ""),
                "proofImageKey": item.get("proofImageKey", ""),
                "taskId": item.get("taskId", ""),
                "taskCategory": item.get("taskCategory", ""),
                "taskTitle": item.get("taskTitle", ""),
            })

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"chatId": chat_id, "messages": messages}),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }