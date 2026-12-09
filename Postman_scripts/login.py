
import requests
import json

# API login URL
URL = "http://localhost:8080/api/login"

# Login credentials
payload = {
    "username": "admin",
    "password": "admin"
}

try:
    # Send POST request
    response = requests.post(
        URL,
        json=payload,
        headers={
            "Content-Type": "application/json"
        },
        timeout=15
    )

    print("Status Code:", response.status_code)

    # Check response
    if response.status_code == 200:
        data = response.json()

        print("\nLogin Successful!")

        # Extract token
        token = data.get("token")

        # Extract user details
        user = data.get("user", {})

        print("\nUser Details:")
        print(json.dumps(user, indent=4))

    else:
        print("\nLogin Failed!")
        print(response.text)

except requests.exceptions.RequestException as e:
        print("API Connection Error:", e)

    




