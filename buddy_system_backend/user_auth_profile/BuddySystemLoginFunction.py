import json
import boto3
from boto3.dynamodb.conditions import Attr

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

    if not username and not password:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Missing 'username' and 'password' in query parameters"}),
        }
    if not username:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Missing 'username' in query parameters"}),
        }
    if not password:
        return {
            "statusCode": 400,
            "headers": headers,
            "body": json.dumps({"message": "Missing 'password' in query parameters"}),
        }

    try:
        response = table.scan(
            FilterExpression=Attr("username").eq(username)
        )
        items = response.get("Items", [])

        if not items:
            return {
                "statusCode": 404,
                "headers": headers,
                "body": json.dumps({"message": "Username does not exist"}),
            }

        user = items[0]
        if user.get("password") != password:
            return {
                "statusCode": 401,
                "headers": headers,
                "body": json.dumps({"message": "Incorrect password"}),
            }

        return {
            "statusCode": 200,
            "headers": headers,
            "body": json.dumps({"message": "User found", "data": user}),
        }

    except Exception as e:
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"message": str(e)}),
        }
