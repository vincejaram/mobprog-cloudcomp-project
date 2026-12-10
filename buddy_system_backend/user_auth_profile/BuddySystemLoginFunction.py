import hashlib
import json
import boto3
from boto3.dynamodb.conditions import Attr


def hash_password(password: str) -> str:
    return hashlib.sha256(password.encode("utf-8")).hexdigest()


def lambda_handler(event, context):
    dynamodb = boto3.resource("dynamodb")
    table = dynamodb.Table("buddy_system_users")

    headers = {
        "Access-Control-Allow-Headers": "Content-Type",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "OPTIONS,POST,GET",
    }

    params = event.get("queryStringParameters") or {}
    username = params.get("username")
    password = params.get("password")

    if not username or not password:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Missing 'username' or 'password' in query parameters"}),
        }

    try:
        hashed_pw = hash_password(password)
        response = table.scan(
            FilterExpression=Attr("username").eq(username)
            & (Attr("password").eq(hashed_pw) | Attr("password").eq(password))
        )

        items = response.get("Items", [])

        if items:
            user_data = dict(items[0])
            user_data.pop("password", None)
            return {
                "statusCode": 200,
                "headers": headers,
                "body": json.dumps({"message": "User found", "data": user_data}),
            }
        else:
            return {
                "statusCode": 404,
                "headers": headers,
                "body": json.dumps({"message": "Invalid username or password"}),
            }

    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }
