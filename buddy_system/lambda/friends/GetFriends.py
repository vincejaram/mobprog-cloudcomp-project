import json
import boto3
from boto3.dynamodb.conditions import Key, Attr

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("buddy_system_friends")

headers = {
    "Access-Control-Allow-Headers": "Content-Type,system-id,user-uuid",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "OPTIONS,GET",
}

def lambda_handler(event, context):
    if event.get("httpMethod") == "OPTIONS":
        return {"statusCode": 200, "headers": headers, "body": json.dumps({"message": "OK"})}

    params = event.get("queryStringParameters") or {}
    req_headers = event.get("headers") or {}
    user_uuid = params.get("userUuid") or req_headers.get("user-uuid")
    status_filter = params.get("status")

    if not user_uuid:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "userUuid is required in query parameters or headers"}),
        }

    try:
        key_expr = Key("userUuid").eq(user_uuid)
        if status_filter:
            response = table.query(
                KeyConditionExpression=key_expr,
                FilterExpression=Attr("status").eq(status_filter),
            )
        else:
            response = table.query(KeyConditionExpression=key_expr)

        friends = []
        for item in response.get("Items", []):
            friends.append({
                "userUuid": item.get("userUuid"),
                "friendUuid": item.get("friendUuid"),
                "friendUsername": item.get("friendUsername", ""),
                "status": item.get("status", "accepted"),
                "streakCount": int(item.get("streakCount", 0)),
                "createdAt": item.get("createdAt", ""),
            })

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"friends": friends}),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }