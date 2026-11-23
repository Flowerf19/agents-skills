USERS = {
    "u-1": {"id": "u-1", "name": "Ada"},
    "u-2": {"id": "u-2", "name": "Linus"},
}


def get_user(user_id: str) -> dict[str, str]:
    if user_id not in USERS:
        raise KeyError(f"Unknown user: {user_id}")
    return USERS[user_id]


def format_greeting(user_id: str) -> str:
    user = get_user(user_id)
    return f"Hello, {user['name']}!"
