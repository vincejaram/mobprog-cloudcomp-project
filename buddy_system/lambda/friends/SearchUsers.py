import json
import boto3
from boto3.dynamodb.conditions import Attr

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table("buddy_system_users")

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
        current_user_uuid = params.get("userUuid") or req_headers.get("user-uuid")
        query = (params.get("username") or params.get("q") or "").strip().lower()

        if not query:
                return {
                        "statusCode": 400,
                        "headers": headers,
                        "body": json.dumps({"message": "username query parameters is required"}),             
                }

        try:
                response = table.scan()
                items = response.get("Items", [])

                while "LastEvaluatedKey" in response:
                        reponse = table.scan(ExclusiveStartKey=response["LastEvaluatedKey"])
                        items.extend(reponse.get("Items", []))

                users = []
                for item in items:
                        user_uuid = item.get("uuid", "")
                        username = item.get("username", "")

                        if current_user_uuid and user_uuid == current_user_uuid:
                                continue

                        if query in username.lower():
                                users.append({
                                        "uuid": user_uuid,
                                        "username": username,
                                        "firstName": item.get("firstName", ""),
                                        "lastName": item.get("lastName", ""),
                                        "bio": item.get("bio", ""),
                                        "profilePicUrl": item.get("profilePicUrl", ""),                                      
                                })
                users.sort(key=lambda u: (u["username"].lower() != query, u["username"].lower()))

                return {
                        "statusCode": 200,
                        "headers": headers,
                        "body": json.dumps({"users": users[:20]}),                     
                }
        except  Exception as e:
                return {
                        "statusCode": 500,
                        "headers": headers,
                        "body": json.dumps({"meassage": str(e)}),
                }