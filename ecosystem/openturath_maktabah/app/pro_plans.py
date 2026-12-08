"""Katalog paket Maktabah Pro, Google Play Billing + RTDN, TTL dinamis, dan halaman Hapus Akun."""
from __future__ import annotations

import base64
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import html
import json
from typing import Any, Awaitable, Callable

import httpx


@dataclass(frozen=True)
class ProPlanSpec:
    plan_id: str
    title_id: str
    subtitle_id: str
    price_idr: int
    regular_price_idr: int
    play_price_idr: int
    duration_days: int
    months_credited: int
    play_product_id: str
    is_intro: bool = False
    is_featured: bool = False


PRO_PLANS: dict[str, ProPlanSpec] = {
    "pro_intro": ProPlanSpec(
        plan_id="pro_intro",
        title_id="Maktabah Pro — Bulan Pertama",
        subtitle_id="Harga intro bulan ke-1 (pengganti free trial)",
        price_idr=9000,
        regular_price_idr=29000,
        play_price_idr=9000,
        duration_days=30,
        months_credited=1,
        play_product_id="maktabah_pro_monthly",
        is_intro=True,
        is_featured=False,
    ),
    "pro_monthly": ProPlanSpec(
        plan_id="pro_monthly",
        title_id="Maktabah Pro — Bulanan",
        subtitle_id="Pembayaran Direct khusus QRIS & dompet digital (non-VA)",
        price_idr=29000,
        regular_price_idr=29000,
        play_price_idr=35000,
        duration_days=30,
        months_credited=1,
        play_product_id="maktabah_pro_monthly",
        is_intro=False,
        is_featured=False,
    ),
    "pro_semiannual": ProPlanSpec(
        plan_id="pro_semiannual",
        title_id="Maktabah Pro — 6 Bulan",
        subtitle_id="Ideal untuk 1 semester kajian & penelitian majelis",
        price_idr=139000,
        regular_price_idr=174000,
        play_price_idr=169000,
        duration_days=180,
        months_credited=6,
        play_product_id="maktabah_pro_semiannual",
        is_intro=False,
        is_featured=False,
    ),
    "pro_yearly": ProPlanSpec(
        plan_id="pro_yearly",
        title_id="Maktabah Pro — Tahunan",
        subtitle_id="Paket utama • hemat ~43% dan menuju milik permanen 24 bulan",
        price_idr=199000,
        regular_price_idr=348000,
        play_price_idr=249000,
        duration_days=365,
        months_credited=12,
        play_product_id="maktabah_pro_yearly",
        is_intro=False,
        is_featured=True,
    ),
}

PLAY_PRODUCT_MAP: dict[str, tuple[str, str]] = {
    "maktabah_pro_monthly": ("subscription", "pro_monthly"),
    "pro-monthly": ("subscription", "pro_monthly"),
    "maktabah_pro_semiannual": ("subscription", "pro_semiannual"),
    "pro-semiannual": ("subscription", "pro_semiannual"),
    "maktabah_pro_yearly": ("subscription", "pro_yearly"),
    "pro-yearly": ("subscription", "pro_yearly"),
    "syarh_al_usus_permanent": ("book", "syarh_al_usus"),
}


def serialize_pro_plans(*, eligible_for_intro: bool = True) -> list[dict[str, Any]]:
    """Kembalikan daftar paket Pro terurut untuk endpoint katalog/plans."""
    order = ["pro_yearly", "pro_semiannual", "pro_monthly", "pro_intro"]
    out: list[dict[str, Any]] = []
    for pid in order:
        spec = PRO_PLANS[pid]
        if spec.is_intro and not eligible_for_intro:
            continue
        out.append(
            {
                "plan_id": spec.plan_id,
                "title_id": spec.title_id,
                "subtitle_id": spec.subtitle_id,
                "price_idr": spec.price_idr,
                "regular_price_idr": spec.regular_price_idr,
                "play_price_idr": spec.play_price_idr,
                "duration_days": spec.duration_days,
                "months_credited": spec.months_credited,
                "play_product_id": spec.play_product_id,
                "is_intro": spec.is_intro,
                "is_featured": spec.is_featured,
                "non_va_only": spec.price_idr < 50000,
            }
        )
    return out


def compute_pro_license_valid_until(now_dt: datetime, pro_expires_at: str | None) -> str:
    """TTL dinamis pendek untuk konten Pro: min(pro_expires_at + 7h grace, now + 30h)."""
    max_window = now_dt + timedelta(days=30)
    if not pro_expires_at:
        return (now_dt + timedelta(days=7)).strftime("%Y-%m-%dT%H:%M:%SZ")
    try:
        parsed = datetime.fromisoformat(pro_expires_at.replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=timezone.utc)
        grace_end = parsed + timedelta(days=7)
        bounded = min(grace_end, max_window)
        if bounded < now_dt:
            bounded = now_dt + timedelta(hours=12)
        return bounded.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    except ValueError:
        return (now_dt + timedelta(days=7)).strftime("%Y-%m-%dT%H:%M:%SZ")


PlayVerifierFn = Callable[[str, str, str, bool], Awaitable[dict[str, Any]]]
RtdnOidcVerifierFn = Callable[[str, str], Awaitable[dict[str, Any]]]


async def default_google_play_verifier(
    *,
    service_account_json: str,
    package_name: str,
    product_id: str,
    purchase_token: str,
    is_subscription: bool,
) -> dict[str, Any]:
    """Verifikasi pembelian ke Google Play Developer API menggunakan Service Account."""
    if not service_account_json.strip():
        raise RuntimeError("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON belum dikonfigurasi.")
    try:
        from google.oauth2 import service_account  # type: ignore[import-not-found]
        from google.auth.transport.requests import Request as GoogleAuthRequest  # type: ignore[import-not-found]
    except ImportError as exc:
        raise RuntimeError("Pustaka google-auth belum terpasang di backend.") from exc

    info = json.loads(service_account_json)
    creds = service_account.Credentials.from_service_account_info(
        info,
        scopes=["https://www.googleapis.com/auth/androidpublisher"],
    )
    creds.refresh(GoogleAuthRequest())
    headers = {"Authorization": f"Bearer {creds.token}"}

    if is_subscription:
        url = (
            f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/"
            f"{package_name}/purchases/subscriptionsv2/tokens/{purchase_token}"
        )
    else:
        url = (
            f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/"
            f"{package_name}/purchases/products/{product_id}/tokens/{purchase_token}"
        )

    async with httpx.AsyncClient(timeout=15.0) as client:
        resp = await client.get(url, headers=headers)
        if resp.status_code >= 400:
            raise ValueError(f"Google Play API menolak token ({resp.status_code}).")
        data = resp.json()

    if is_subscription:
        state = str(data.get("subscriptionState") or "")
        line_items = data.get("lineItems") or []
        first = line_items[0] if line_items else {}
        expiry = str(first.get("expiryTime") or "")
        auto_renew = bool((first.get("autoRenewingPlan") or {}).get("autoRenewEnabled", False))
        active = state in {"SUBSCRIPTION_STATE_ACTIVE", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD"}
        return {
            "valid": active,
            "state": state,
            "expires_at": expiry,
            "auto_renew": auto_renew,
            "order_id": str(data.get("latestOrderId") or ""),
        }

    purchase_state = int(data.get("purchaseState", -1))
    return {
        "valid": purchase_state == 0,
        "state": "PURCHASED" if purchase_state == 0 else "CANCELED_OR_PENDING",
        "expires_at": None,
        "auto_renew": False,
        "order_id": str(data.get("orderId") or ""),
    }


async def default_verify_rtdn_oidc(bearer_token: str, expected_audience: str) -> dict[str, Any]:
    """Verifikasi Bearer OIDC Google Pub/Sub Push ke RTDN."""
    if not expected_audience.strip():
        raise RuntimeError("GOOGLE_PLAY_RTDN_AUDIENCE belum dikonfigurasi.")
    try:
        from google.oauth2 import id_token  # type: ignore[import-not-found]
        from google.auth.transport.requests import Request as GoogleAuthRequest  # type: ignore[import-not-found]
    except ImportError as exc:
        raise RuntimeError("Pustaka google-auth belum terpasang untuk verifikasi OIDC RTDN.") from exc

    claims = id_token.verify_oauth2_token(
        bearer_token,
        GoogleAuthRequest(),
        audience=expected_audience,
    )
    if not claims.get("email_verified"):
        raise ValueError("Klaim OIDC Pub/Sub email belum terverifikasi.")
    return dict(claims)


def decode_rtdn_pubsub_envelope(body: dict[str, Any]) -> tuple[str, dict[str, Any]]:
    """Ekstrak messageId dan payload notifikasi Google Play dari Pub/Sub envelope."""
    msg = body.get("message") or {}
    msg_id = str(msg.get("messageId") or body.get("messageId") or "").strip()
    raw_data = str(msg.get("data") or "").strip()
    if not raw_data:
        raise ValueError("Payload message.data RTDN kosong.")
    padded = raw_data + ("=" * ((4 - len(raw_data) % 4) % 4))
    decoded = json.loads(base64.b64decode(padded).decode("utf-8"))
    if not isinstance(decoded, dict):
        raise ValueError("Format notifikasi RTDN tidak valid.")
    return msg_id, decoded


RTDN_TYPE_STATUS: dict[int, tuple[str, bool | None]] = {
    1: ("active", None),       # SUBSCRIPTION_RECOVERED
    2: ("active", True),       # SUBSCRIPTION_RENEWED
    3: ("canceled", False),    # SUBSCRIPTION_CANCELED (masih aktif hingga expires_at)
    4: ("active", None),       # SUBSCRIPTION_PURCHASED
    5: ("on_hold", False),     # SUBSCRIPTION_ON_HOLD
    6: ("grace", None),        # SUBSCRIPTION_IN_GRACE_PERIOD
    7: ("active", True),       # SUBSCRIPTION_RESTARTED
    12: ("revoked", False),    # SUBSCRIPTION_REVOKED
    13: ("expired", False),    # SUBSCRIPTION_EXPIRED
}


def build_account_delete_html(
    *,
    status_message: str = "",
    error_message: str = "",
    email_prefill: str = "",
    mode: str = "request",
) -> str:
    """Bangun halaman web resmi Hapus Akun (Data Safety Google Play)."""
    escaped_email = html.escape(email_prefill)
    banner = ""
    if status_message:
        banner = f'<div class="alert ok">{html.escape(status_message)}</div>'
    elif error_message:
        banner = f'<div class="alert err">{html.escape(error_message)}</div>'

    confirm_checked = 'checked' if mode == 'deleted' else ''
    return f"""<!doctype html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Penghapusan Akun — Maktabah Fikih Tahawwulat</title>
<style>
  :root {{ --ink:#111111; --muted:#5c5c5c; --paper:#faf9f6; --card:#ffffff; --line:#e2e0da; --err:#9b1c1c; }}
  * {{ box-sizing: border-box; }}
  body {{ margin:0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; background:var(--paper); color:var(--ink); line-height:1.6; }}
  .wrap {{ max-width: 620px; margin: 40px auto; padding: 0 20px; }}
  .card {{ background:var(--card); border:1px solid var(--line); border-radius:14px; padding:28px; }}
  .eyebrow {{ font-size:12px; letter-spacing:0.08em; text-transform:uppercase; color:var(--muted); font-weight:600; }}
  h1 {{ margin:8px 0 10px; font-size:24px; line-height:1.25; }}
  p, li {{ font-size:14px; color:#2b2b2b; }}
  ul {{ padding-left:18px; margin:10px 0 18px; }}
  label {{ display:block; font-size:13px; font-weight:600; margin:14px 0 6px; }}
  input[type=email], input[type=password], input[type=text] {{
    width:100%; padding:11px 12px; border:1px solid var(--line); border-radius:9px; font-size:14px; background:#fff;
  }}
  .row {{ display:flex; gap:10px; flex-wrap:wrap; margin-top:16px; }}
  button {{ cursor:pointer; border-radius:9px; padding:11px 16px; font-size:14px; font-weight:600; border:1px solid var(--ink); }}
  .btn-primary {{ background:var(--ink); color:#fff; }}
  .btn-secondary {{ background:#fff; color:var(--ink); }}
  .alert {{ padding:12px 14px; border-radius:10px; margin-bottom:16px; font-size:13.5px; }}
  .alert.ok {{ background:#f2f4f0; border:1px solid #c5cec0; }}
  .alert.err {{ background:#fdf2f2; border:1px solid #e6b8b8; color:var(--err); }}
  .chk {{ display:flex; gap:8px; align-items:flex-start; font-size:13px; color:var(--muted); margin-top:14px; }}
</style>
</head>
<body>
  <div class="wrap">
    <div class="card">
      <div class="eyebrow">OpenTurath AI · Data Safety</div>
      <h1>Penghapusan Akun Maktabah Fikih Tahawwulat</h1>
      {banner}
      <p>Anda dapat menghapus akun dan seluruh data terkait secara permanen dari server kami melalui halaman ini atau langsung dari menu <strong>Profil → Hapus Akun</strong> di dalam aplikasi.</p>
      <ul>
        <li><strong>Data yang dihapus:</strong> profil akun, perangkat terhubung, markah &amp; catatan tersinkron, progres membaca, dan token sesi.</li>
        <li><strong>Data yang ditahan sementara sesuai hukum:</strong> catatan transaksi keuangan (invoice/pajak) disimpan sesuai ketentuan perpajakan Indonesia tanpa profil akun aktif.</li>
        <li><strong>Catatan langganan toko:</strong> untuk menghentikan perpanjangan otomatis Google Play, batalkan juga langganan pada menu <em>Payments &amp; subscriptions</em> di Google Play.</li>
      </ul>

      <form method="post" action="/account-delete">
        <label for="email">Email Akun</label>
        <input id="email" name="email" type="email" required value="{escaped_email}" placeholder="nama@email.com">

        <label for="password">Kata Sandi Akun (kosongkan jika ingin verifikasi via Kode OTP Email)</label>
        <input id="password" name="password" type="password" placeholder="Masukkan kata sandi atau kosongkan">

        <label for="otp_code">Kode OTP Email (isi jika tidak memakai kata sandi)</label>
        <input id="otp_code" name="otp_code" type="text" placeholder="6 digit kode OTP">

        <label class="chk">
          <input type="checkbox" name="confirm" value="1" {confirm_checked} required>
          <span>Saya memahami penghapusan akun bersifat permanen dan mencabut seluruh lisensi perangkat aktif saya.</span>
        </label>

        <div class="row">
          <button type="submit" name="action" value="send_otp" class="btn-secondary" formnovalidate>Kirim Kode OTP ke Email</button>
          <button type="submit" name="action" value="delete_now" class="btn-primary">Hapus Akun Permanen</button>
        </div>
      </form>
    </div>
  </div>
</body>
</html>"""
