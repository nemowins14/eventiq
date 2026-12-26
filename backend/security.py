"""Security: password hashing, session tokens and ticket codes."""
import hashlib
import hmac
import os
import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path

import jwt

HASH_ROUNDS = 600_000
TOKEN_DAYS = 7
REPORT_KEY_DAYS = 120  # one semester


# ---------------------------------------------------------------- passwords


def hash_password(password):
    """PBKDF2 with a random salt. The password itself is never stored."""
    salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, HASH_ROUNDS)
    return f"{salt.hex()}${digest.hex()}"


def check_password(password, stored):
    salt, digest = stored.split("$")
    attempt = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), HASH_ROUNDS)
    return hmac.compare_digest(attempt.hex(), digest)


# ---------------------------------------------------------------- tokens


def load_secret():
    """Use EVENTIQ_SECRET if it is set. Otherwise create a private key file once."""
    if os.getenv("EVENTIQ_SECRET"):
        return os.environ["EVENTIQ_SECRET"]
    file = Path(__file__).with_name("secret.key")
    if not file.exists():
        file.write_text(secrets.token_hex(32))
        file.chmod(0o600)
    return file.read_text().strip()


SECRET = load_secret()


def create_token(user_id):
    expires = datetime.now(timezone.utc) + timedelta(days=TOKEN_DAYS)
    return jwt.encode({"sub": str(user_id), "exp": expires}, SECRET, algorithm="HS256")


def read_token(token):
    """Return the user ID, or None if the token is wrong or has expired."""
    try:
        return int(jwt.decode(token, SECRET, algorithms=["HS256"])["sub"])
    except (jwt.InvalidTokenError, KeyError, ValueError):
        return None


# ---------------------------------------------------------------- keys for Power BI


def password_mark(user):
    """Changes with the password, so a new password also ends the old report keys."""
    return hashlib.sha256(user.password_hash.encode()).hexdigest()[:16]


def create_report_key(user):
    """A key that can only read the report tables. It cannot be used to log in."""
    expires = datetime.now(timezone.utc) + timedelta(days=REPORT_KEY_DAYS)
    return jwt.encode({"sub": str(user.user_id), "aud": "reports", "mark": password_mark(user),
                       "exp": expires}, SECRET, algorithm="HS256")


def report_key_is_valid(key, user):
    try:
        data = jwt.decode(key, SECRET, algorithms=["HS256"], audience="reports")
    except jwt.InvalidTokenError:
        return False
    return data.get("sub") == str(user.user_id) and data.get("mark") == password_mark(user)


# ---------------------------------------------------------------- tickets


def new_ticket_code():
    """A random code that cannot be guessed and says nothing about the student."""
    return secrets.token_urlsafe(24)
