import json
import boto3
from boto3.dynamodb.conditions import Key, Attr

dynamodb = boto3.resource("dynamodb")
friends_table = dynamodb.Table("buddy_system_friends")
USERS_TABLE_NAME = "buddy_system_users"

headers = {
    "Access-Control-Allow-Headers": "Content-Type,system-id,user-uuid",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "OPTIONS,GET",
}


def _fetch_user_profiles(friend_uuids):
    unique_uuids = list({uid for uid in friend_uuids if uid})
    profiles = {}

    for i in range(0, len(unique_uuids), 100):
        chunk = unique_uuids[i : i + 100]
        response = dynamodb.batch_get_item(
            RequestItems={
                USERS_TABLE_NAME: {
                    "Keys": [{"uuid": uid} for uid in chunk],
                    "ProjectionExpression": "#u, username, profilePicUrl",
                    "ExpressionAttributeNames": {"#u": "uuid"},
                }
            }
        )
        for user in response.get("Responses", {}).get(USERS_TABLE_NAME, []):
            profiles[user["uuid"]] = {
                "username": user.get("username", ""),
                "profilePicUrl": user.get("profilePicUrl", ""),
            }

    return profiles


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
            response = friends_table.query(
                KeyConditionExpression=key_expr,
                FilterExpression=Attr("status").eq(status_filter),
            )
        else:
            response = friends_table.query(KeyConditionExpression=key_expr)

        items = response.get("Items", [])
        profiles = _fetch_user_profiles([item.get("friendUuid") for item in items])

        friends = []
        for item in items:
            f_uuid = item.get("friendUuid", "")
            profile = profiles.get(f_uuid, {})
            friends.append({
                "userUuid": item.get("userUuid"),
                "friendUuid": f_uuid,
                "friendUsername": profile.get("username") or item.get("friendUsername", ""),
                "profilePicUrl": profile.get("profilePicUrl", ""),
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


