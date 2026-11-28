"""Hermes Orchestrator -> Google AI Studio Paid Tier (Gemini 4 Hydrogen) driver.

Enforces:
- Paid Tier billing flag (Zero AI Training contractual guarantee)
- Ready for Hermes Google OAuth (2 Dec 2026) alongside Paid API Key
- Cross-page context stitching (prev_page_tail read-only) & anti-ta'qibah deduplication
- Strict filological transcription prompt (no spelling modernization, no verse word deletion, [غير مقروء])
- Exponential backoff rate limiter + auto-pause after 5 consecutive errors + Telegram owner alert
- Actual token cost tracking in IDR
"""
from __future__ import annotations

import base64
import json
import logging
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import httpx

from app.config import Settings
from app.telegram_bot import TelegramOwnerBot

logger = logging.getLogger("openturath.manuskrip.hermes")

MAX_CONSECUTIVE_ERRORS = 5

STRICT_FILOLOGICAL_SYSTEM_PROMPT = """أنت ناسخ ومفهرس مخطوطات عربية خبير ضمن منظومة OpenTurath Manuskrip.
التزم بالقواعد الصارمة التالية بلا استثناء:
1. النسخ الأمين حرفياً: لا تغيّر إملاء المؤلف أو اللهجة التراثية (مثال: «لا تستسهلون» تبقى «لا تستسهلون» ولا تُبدّل بـ «لا تتساهلون»).
2. الشعر العربي: انقل كل شطر كاملاً دون حذف أي كلمة، بصيغة مصفوفة أزواج [الصدر، العجز].
3. الأجزاء المطموسة أو التالفة: لا تخمّنها أبداً، وضع مكانها العلامة الدقيقة [غير مقروء].
4. الآيات القرآنية: اضبطها بالتشكيل الكامل بين ﴿...﴾ متبوعة بـ [اسم السورة: رقم الآية].
5. الاستمرارية ومنع تكرار التعقيبة: إن أُرسل إليك prev_page_tail (آخر 3 أسطر من الصفحة السابقة)، استعن به لوصل الجمل المقطوعة، وتجاهل كلمة التعقيبة في أسفل يسار الصفحة السابقة حتى لا تتكرر مرتين.
6. أعد النتيجة حصراً بصيغة JSON صالحة بالحقول:
   {"paragraphs": [...], "verses": [["صدر", "عجز"]], "footnotes": ["(١) ..."], "notes": [...], "tail_lines": ["..."]}
"""


@dataclass
class TranscriptionResult:
    paragraphs: list[str]
    verses: list[list[str]] = field(default_factory=list)
    footnotes: list[str] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)
    tail_lines: list[str] = field(default_factory=list)
    input_tokens: int = 0
    output_tokens: int = 0
    token_cost_idr: int = 0
    raw_text: str = ""

    def full_arabic_text(self) -> str:
        parts = list(self.paragraphs)
        for v in self.verses:
            if isinstance(v, list) and len(v) == 2:
                parts.append(f"{v[0]}   {v[1]}")
        return "\n".join(p for p in parts if p)


class HermesPauseError(RuntimeError):
    """Raised when 5 consecutive AI Studio errors trigger automatic worker pause."""


class HermesDriver:
    def __init__(self, settings: Settings, tg_bot: TelegramOwnerBot | None = None):
        self.settings = settings
        self.tg_bot = tg_bot
        self.consecutive_errors = 0
        self._last_call_ts = 0.0
        self.min_interval_sec = 0.25

    def assert_paid_tier_privacy_compliance(self) -> None:
        if self.settings.ai_studio_billing_tier != "paid":
            raise RuntimeError(
                "PELANGGARAN PRIVASI: AI_STUDIO_BILLING_TIER wajib 'paid' (Google AI Studio Paid Tier). "
                "Free Tier dilarang untuk naskah pelanggan demi jaminan Zero AI Training."
            )

    def _load_hermes_oauth_token(self) -> str | None:
        """Hook for Hermes official Google OAuth (active 2 December 2026)."""
        if not self.settings.hermes_oauth_enabled or not self.settings.hermes_oauth_credentials_path:
            return None
        cred_path = Path(self.settings.hermes_oauth_credentials_path)
        if not cred_path.exists():
            return None
        data = json.loads(cred_path.read_text(encoding="utf-8"))
        return data.get("access_token") or None

    def _compute_token_cost_idr(self, in_tokens: int, out_tokens: int) -> int:
        cost_in = (in_tokens / 1_000_000.0) * self.settings.ai_input_cost_per_1m_idr
        cost_out = (out_tokens / 1_000_000.0) * self.settings.ai_output_cost_per_1m_idr
        return max(0, round(cost_in + cost_out))

    def build_user_prompt(
        self,
        include_complete: bool,
        prev_page_tail: list[str] | None = None,
        retry_hint: str = "",
    ) -> str:
        lines = [
            "انسخ النص العربي في هذه الصورة بدقة تامة وفق القواعد الصارمة.",
            "أضف هوامش توضيحية وملاحظات وصفية للمخطوطة." if include_complete else "لا تضف هوامش توضيحية إضافية (باقة قياسية).",
        ]
        if prev_page_tail:
            tail_joined = "\n".join(prev_page_tail[-3:])
            lines.append(f"prev_page_tail (للقراءة فقط لوصل السياق ومنع تكرار التعقيبة):\n{tail_joined}")
        if retry_hint:
            lines.append(f"تنبيه إعادة المحاولة: {retry_hint}")
        return "\n\n".join(lines)

    def transcribe_page(
        self,
        image_path: Path,
        include_complete: bool = False,
        prev_page_tail: list[str] | None = None,
        retry_hint: str = "",
    ) -> TranscriptionResult:
        self.assert_paid_tier_privacy_compliance()

        # Dev/Test deterministic mock when no API key is configured outside production
        oauth_token = self._load_hermes_oauth_token()
        if not self.settings.ai_studio_api_key and not oauth_token:
            if self.settings.env == "production":
                raise RuntimeError("AI_STUDIO_PAID_API_KEY atau Hermes OAuth wajib dikonfigurasi di produksi.")
            return self._mock_transcribe(image_path, include_complete)

        # Gentle rate limiter
        elapsed = time.monotonic() - self._last_call_ts
        if elapsed < self.min_interval_sec:
            time.sleep(self.min_interval_sec - elapsed)
        self._last_call_ts = time.monotonic()

        img_b64 = base64.b64encode(image_path.read_bytes()).decode("ascii")
        user_prompt = self.build_user_prompt(include_complete, prev_page_tail, retry_hint)

        endpoint = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self.settings.ai_studio_model}:generateContent"
        )
        headers = {"Content-Type": "application/json"}
        params: dict[str, str] = {}
        if oauth_token:
            headers["Authorization"] = f"Bearer {oauth_token}"
        else:
            params["key"] = self.settings.ai_studio_api_key

        body = {
            "systemInstruction": {"parts": [{"text": STRICT_FILOLOGICAL_SYSTEM_PROMPT}]},
            "contents": [
                {
                    "role": "user",
                    "parts": [
                        {"text": user_prompt},
                        {"inlineData": {"mimeType": "image/jpeg", "data": img_b64}},
                    ],
                }
            ],
            "generationConfig": {
                "temperature": 0.1,
                "responseMimeType": "application/json",
            },
        }

        last_err: Exception | None = None
        for attempt in range(3):
            try:
                with httpx.Client(timeout=90.0) as client:
                    resp = client.post(endpoint, headers=headers, params=params, json=body)
                if resp.status_code == 429 or resp.status_code >= 500:
                    raise httpx.HTTPStatusError(
                        f"AI Studio HTTP {resp.status_code}",
                        request=resp.request,
                        response=resp,
                    )
                resp.raise_for_status()
                payload = resp.json()
                self.consecutive_errors = 0
                return self._parse_response(payload)
            except Exception as exc:
                last_err = exc
                backoff = min(16.0, (2 ** attempt) * 1.5)
                logger.warning("Hermes AI Studio attempt %d failed: %s (sleep %.1fs)", attempt + 1, exc, backoff)
                time.sleep(backoff)

        self.consecutive_errors += 1
        if self.consecutive_errors >= MAX_CONSECUTIVE_ERRORS:
            msg = (
                f"Worker otomatis DIJEDA setelah {self.consecutive_errors} error beruntun ke Google AI Studio "
                f"({self.settings.ai_studio_model}). Error terakhir: {last_err}"
            )
            if self.tg_bot:
                self.tg_bot.send_alert(msg)
            raise HermesPauseError(msg) from last_err

        raise RuntimeError(f"Gagal memanggil Google AI Studio: {last_err}") from last_err

    def _parse_response(self, payload: dict[str, Any]) -> TranscriptionResult:
        usage = payload.get("usageMetadata") or {}
        in_tok = int(usage.get("promptTokenCount") or 0)
        out_tok = int(usage.get("candidatesTokenCount") or 0)
        cost_idr = self._compute_token_cost_idr(in_tok, out_tok)

        candidates = payload.get("candidates") or []
        raw_text = ""
        if candidates:
            parts = ((candidates[0].get("content") or {}).get("parts")) or []
            raw_text = "".join(p.get("text", "") for p in parts)

        parsed: dict[str, Any] = {}
        try:
            parsed = json.loads(raw_text)
        except json.JSONDecodeError:
            parsed = {"paragraphs": [raw_text.strip()] if raw_text.strip() else []}

        paragraphs = [str(p).strip() for p in (parsed.get("paragraphs") or []) if str(p).strip()]
        verses = [
            [str(v[0]).strip(), str(v[1]).strip()]
            for v in (parsed.get("verses") or [])
            if isinstance(v, list) and len(v) >= 2
        ]
        footnotes = [str(f).strip() for f in (parsed.get("footnotes") or []) if str(f).strip()]
        notes = [str(n).strip() for n in (parsed.get("notes") or []) if str(n).strip()]
        tail_lines = [str(t).strip() for t in (parsed.get("tail_lines") or []) if str(t).strip()]
        if not tail_lines and paragraphs:
            tail_lines = paragraphs[-1].splitlines()[-3:]

        return TranscriptionResult(
            paragraphs=paragraphs,
            verses=verses,
            footnotes=footnotes,
            notes=notes,
            tail_lines=tail_lines,
            input_tokens=in_tok,
            output_tokens=out_tok,
            token_cost_idr=cost_idr,
            raw_text=raw_text,
        )

    def _mock_transcribe(self, image_path: Path, include_complete: bool) -> TranscriptionResult:
        paragraphs = [
            "شكر نعمة البصر. وقال أيضا رضي الله عنه: إذا جاء في المذاكرة شيء من سير السلف فاكتبوه، لا تستسهلون، إذا ما انتفعتم به أنتم انتفع به غيركم.",
            "العلم هذا شريف ولا شيء أشرف منه، قال الله تعالى: ﴿شَهِدَ اللَّهُ أَنَّهُ لَا إِلَٰهَ إِلَّا هُوَ وَالْمَلَائِكَةُ وَأُولُو الْعِلْمِ﴾ [آل عمران: ١٨].",
        ]
        verses = [
            ["تموت الخبايا في الزوايا وما لها", "من الناس بين الناس في الناس ذاكر"],
            ["تفوت كرامات الرجال شواردا", "إذا لم تقيدها علينا الدفاتر"],
        ]
        footnotes = ["(١) رتوش: تعبير حضرمي دارج بمعنى الإهمال."] if include_complete else []
        return TranscriptionResult(
            paragraphs=paragraphs,
            verses=verses,
            footnotes=footnotes,
            notes=["[dev-mock] hasil simulasi lokal tanpa kunci AI Studio"],
            tail_lines=[paragraphs[-1]],
            input_tokens=1400,
            output_tokens=620,
            token_cost_idr=self._compute_token_cost_idr(1400, 620),
            raw_text=json.dumps({"paragraphs": paragraphs, "verses": verses}, ensure_ascii=False),
        )
