import json
import boto3

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("buddy_system_friends")

headers = {
    "Access-Control-Allow-Headers": "Content-Type,system-id,user-uuid",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "OPTIONS,DELETE,POST",
}


def lambda_handler(event, context):
    if event.get("httpMethod") == "OPTIONS":
        return {"statusCode": 200, "headers": headers, "body": json.dumps({"message": "OK"})}

    params = event.get("queryStringParameters") or {}
    body = {}
    if event.get("body"):
        try:
            body = json.loads(event.get("body") or "{}")
        except Exception:
            return {
                "statusCode": 400,
                "headers": headers,
                "body": json.dumps({"message": "Invalid JSON body"}),
            }

    user_uuid = params.get("userUuid") or body.get("userUuid")
    friend_uuid = params.get("friendUuid") or body.get("friendUuid")

    if not user_uuid or not friend_uuid:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "userUuid and friendUuid are required"}),
        }

    try:
        table.delete_item(Key={"userUuid": user_uuid, "friendUuid": friend_uuid})
        table.delete_item(Key={"userUuid": friend_uuid, "friendUuid": user_uuid})

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({
                "message": "Friend removed successfully",
                "userUuid": user_uuid,
                "friendUuid": friend_uuid,
            }),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }