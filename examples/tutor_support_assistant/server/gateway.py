"""Support gateway: the only backend the on-device assistant talks to.

A small reference server for the tutorial "Build a support assistant for
a delivery app". Python standard library only, so `python3 gateway.py`
runs anywhere. It shows the checks a real gateway makes, in order:

  1. who is calling: a short-lived token, issued only after the app
     proved it is your genuine app (App Attest / Play Integrity) and
     the user is signed in
  2. what they may see: the user id comes from the token, never from
     the request or the model, so one user can't read another's orders
  3. how much: only the fields the assistant needs, rate limited
  4. what they may change: write actions need the user's tap in the UI
     and are re-checked here, whatever the model asked for

DEV MODE (GATEWAY_DEV=1, the default here) accepts the attestation
string "dev" instead of a real App Attest / Play Integrity proof, and a
fake sign-in. Never deploy with dev mode on.
"""
import base64
import hashlib
import hmac
import json
import os
import re
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DEV = os.environ.get("GATEWAY_DEV", "1") == "1"
# signs session tokens; in production load it from a secret manager
SECRET = os.environ.get("GATEWAY_SECRET", "dev-only-secret").encode()
TOKEN_TTL_S = 15 * 60
RATE_PER_MIN = 30
PORT = int(os.environ.get("PORT", "8787"))

# ---------------------------------------------------------------------
# Stand-in for your internal services (orders, payments, couriers).
# The phone never talks to these, and never holds their credentials.
# ---------------------------------------------------------------------

NOW = int(time.time())
HOUR = 3600
ORDERS = {
    "A-1042": dict(user="u_ada", restaurant="Green Bowl",
                   items=[("Falafel bowl", 11.50), ("Lemonade", 3.00)],
                   status="delivered", placed=NOW - 26 * HOUR,
                   delivered=NOW - 25 * HOUR, total=17.40,
                   address="12 Harbour St, flat 4", card="visa 4242"),
    "A-1057": dict(user="u_ada", restaurant="Pizza Nonna",
                   items=[("Margherita", 9.00), ("Tiramisu", 5.50)],
                   status="on_the_way", placed=NOW - HOUR // 2,
                   eta=NOW + 12 * 60, courier_note="Stuck at a red light",
                   total=16.90, address="12 Harbour St, flat 4",
                   card="visa 4242"),
    "A-0990": dict(user="u_ada", restaurant="Sushi Port",
                   items=[("Salmon set", 18.00)],
                   status="delivered", placed=NOW - 9 * 24 * HOUR,
                   delivered=NOW - 9 * 24 * HOUR + HOUR, total=21.00,
                   address="12 Harbour St, flat 4", card="visa 4242"),
    # another user's order: Ada's assistant must never see it
    "B-2001": dict(user="u_ben", restaurant="Taco Lane",
                   items=[("Tacos", 8.00)], status="delivered",
                   placed=NOW - 2 * HOUR, delivered=NOW - HOUR,
                   total=10.50, address="3 Hill Rd", card="mc 5454"),
}
REFUND_WINDOW_S = 48 * HOUR
REFUNDS = {}       # idempotency key -> response
RATE = {}          # user -> [timestamps]


def audit(user, action, detail):
    # in production: an append-only log your support team can review
    print(json.dumps(dict(t=int(time.time()), user=user,
                          action=action, detail=detail)), flush=True)

# ---------------------------------------------------------------------
# 1. Who is calling: attestation + sign-in -> short-lived token
# ---------------------------------------------------------------------


def verify_attestation(platform, proof, request_hash):
    """True if the request comes from your genuine, unmodified app.

    iOS (App Attest): on first launch verify the attestation object
    from DCAppAttestService.attestKey (certificate chain to Apple's App
    Attest root, your app id, the key id) and store the public key; on
    each session verify an assertion from generateAssertion over
    request_hash and check its counter grows.
    Android (Play Integrity): POST the token to
    playintegrity.googleapis.com/v1/<package>:decodeIntegrityToken with
    a service account, then check requestDetails.requestHash ==
    request_hash, appIntegrity.appRecognitionVerdict ==
    PLAY_RECOGNIZED and deviceIntegrity. Decode each token once.
    """
    if DEV:
        return proof == "dev"
    raise NotImplementedError("wire App Attest / Play Integrity here")


def verify_sign_in(user_session):
    """Your normal login: the user's session or OAuth token -> user id."""
    if DEV:
        return {"dev-ada": "u_ada", "dev-ben": "u_ben"}.get(user_session)
    raise NotImplementedError("call your identity provider here")


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def issue_token(user, device):
    body = b64(json.dumps(dict(sub=user, dev=device,
                               exp=int(time.time()) + TOKEN_TTL_S,
                               scope="support")).encode())
    sig = b64(hmac.new(SECRET, body.encode(), hashlib.sha256).digest())
    return body + "." + sig


def check_token(header):
    """Bearer token -> user id, or None."""
    if not header or not header.startswith("Bearer "):
        return None
    try:
        body, sig = header[7:].split(".")
    except ValueError:
        return None
    good = b64(hmac.new(SECRET, body.encode(), hashlib.sha256).digest())
    if not hmac.compare_digest(sig, good):
        return None
    claims = json.loads(base64.urlsafe_b64decode(body + "=="))
    if claims["exp"] < time.time() or claims["scope"] != "support":
        return None
    return claims["sub"]

# ---------------------------------------------------------------------
# 2 and 3. What they may see, and how much
# ---------------------------------------------------------------------


def summary(oid, o):
    # only what the assistant needs: no address, no card, no other user
    s = dict(order_id=oid, restaurant=o["restaurant"], status=o["status"],
             placed_hours_ago=round((NOW - o["placed"]) / HOUR, 1),
             total_eur=o["total"])
    if "eta" in o:
        s["eta_minutes"] = max(0, round((o["eta"] - time.time()) / 60))
    return s


def details(oid, o):
    d = summary(oid, o)
    d["items"] = [dict(name=n, price_eur=p) for n, p in o["items"]]
    if "delivered" in o:
        left = o["delivered"] + REFUND_WINDOW_S - time.time()
        d["refund_window_hours_left"] = max(0, round(left / HOUR, 1))
    if "courier_note" in o:
        # text written by someone else: the app treats it as data
        d["courier_note"] = o["courier_note"]
    return d


def rate_ok(user):
    now = time.time()
    recent = [t for t in RATE.get(user, []) if now - t < 60]
    RATE[user] = recent + [now]
    return len(recent) < RATE_PER_MIN

# ---------------------------------------------------------------------
# 4. What they may change: a refund request, confirmed by the user
# ---------------------------------------------------------------------


def refund_request(user, oid, body, key):
    if key in REFUNDS:
        # same tap sent twice (retry, double tap): same answer
        return 200, REFUNDS[key]
    o = ORDERS.get(oid)
    if not o or o["user"] != user:
        return 404, dict(error="no such order")
    if not body.get("confirmed_by_user"):
        return 400, dict(error="the user must confirm in the app")
    if o["status"] != "delivered":
        return 409, dict(error="order not delivered yet")
    if time.time() > o["delivered"] + REFUND_WINDOW_S:
        return 409, dict(error="refund window closed")
    names = {n for n, _ in o["items"]}
    items = [i for i in body.get("items", []) if i in names]
    if not items:
        return 400, dict(error="no item of this order named")
    amount = sum(p for n, p in o["items"] if n in items)
    res = dict(request_id="R-" + uuid.uuid4().hex[:6].upper(),
               order_id=oid, items=items, amount_eur=amount,
               status="pending_review",
               message="A support agent reviews it within 24 hours.")
    REFUNDS[key] = res
    audit(user, "refund_request", res)
    return 201, res

# ---------------------------------------------------------------------
# HTTP
# ---------------------------------------------------------------------


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, obj):
        data = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}")

    def user(self):
        user = check_token(self.headers.get("Authorization"))
        if not user:
            self.reply(401, dict(error="sign in again"))
            return None
        if not rate_ok(user):
            self.reply(429, dict(error="slow down"))
            return None
        return user

    def do_POST(self):
        if self.path == "/v1/session":
            b = self.body()
            ok = verify_attestation(b.get("platform"), b.get("attestation"),
                                    b.get("request_hash"))
            user = verify_sign_in(b.get("user_session"))
            if not ok or not user:
                return self.reply(403, dict(error="not a trusted app or user"))
            audit(user, "session", dict(device=b.get("device_id")))
            return self.reply(200, dict(token=issue_token(user,
                                                          b.get("device_id")),
                                        expires_in=TOKEN_TTL_S))
        m = re.fullmatch(r"/v1/me/orders/([\w-]+)/refund-requests", self.path)
        if m:
            user = self.user()
            if user:
                key = self.headers.get("Idempotency-Key") or ""
                if not key:
                    return self.reply(400, dict(error="Idempotency-Key needed"))
                self.reply(*refund_request(user, m.group(1), self.body(), key))
            return
        self.reply(404, dict(error="not found"))

    def do_GET(self):
        user = self.user()
        if not user:
            return
        if self.path == "/v1/me/orders":
            mine = sorted(((k, o) for k, o in ORDERS.items()
                           if o["user"] == user),
                          key=lambda kv: -kv[1]["placed"])[:5]
            audit(user, "list_orders", len(mine))
            return self.reply(200, dict(orders=[summary(k, o)
                                                for k, o in mine]))
        m = re.fullmatch(r"/v1/me/orders/([\w-]+)", self.path)
        if m:
            o = ORDERS.get(m.group(1))
            audit(user, "order_details", m.group(1))
            if not o or o["user"] != user:
                # same answer for "not yours" and "doesn't exist"
                return self.reply(404, dict(error="no such order"))
            return self.reply(200, details(m.group(1), o))
        self.reply(404, dict(error="not found"))

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    print(f"support gateway on http://localhost:{PORT}"
          + ("  (DEV MODE: fake attestation and sign-in)" if DEV else ""),
          flush=True)
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
