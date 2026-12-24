"""Gemini للأسلوب فقط: يعيد صياغة جمل البوت الثابتة بلهجة ودودة.

لا يُرسل إليه أي شيء من رسائل المريض أو بياناته، ولا يتخذ أي قرار.
منطق الحجز كله في rules_bot.
"""
import json
import logging
import random
import re

log = logging.getLogger("iyadati")
URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"

# يجب أن تطابق نصوص rules_bot حرفياً (يوجد اختبار لذلك).
PHRASES = [
    "اكتب الاسم الثلاثي للمريض:",
    "الجنس؟",
    "العمر بالسنوات؟",
    "رقم الهوية؟",
    "هل لديه حساسية؟ من ماذا؟",
    "هل لديه أمراض مزمنة؟",
    "ما الأدوية التي يتناولها حالياً؟",
    "هل في العائلة أمراض وراثية أو مزمنة؟",
    "اسم شركة التأمين الصحي؟",
    "نحتاج الاسم الثلاثي كاملاً.",
    "ما سبب الزيارة (الشكوى الأساسية)؟",
    "اختر الطبيب:",
    "الحجز لمن؟",
    "اختر اليوم:",
    "اختر الوقت:",
    "أي موعد تريد إلغاءه؟",
    "متأكد من الإلغاء؟",
    "تم إلغاء الموعد.",
    "لا توجد مواعيد قادمة على رقمك.",
    "لتأكيد هويتك اضغط زر مشاركة رقم الجوال 👇",
    "أرسل رقماً من القائمة، أو 0 للرجوع.",
]

PROMPT = """أعد صياغة كل جملة بثلاث صيغ عربية ودودة وبسيطة كأنها من موظف استقبال لطيف.
حافظ على المعنى تماماً، وعلى أي رقم كما هو، ولا تضف معلومات أو نصائح. سطر واحد لكل صيغة.
أعد JSON فقط: مصفوفة بنفس ترتيب الجمل، كل عنصر مصفوفة من ثلاث صيغ.
الجمل:
"""


def _safe(original: str, variant) -> bool:
    """نرفض أي صيغة طويلة أو متعددة الأسطر أو غيّرت الأرقام."""
    return (isinstance(variant, str) and 0 < len(variant.strip()) <= len(original) * 2 + 40
            and "\n" not in variant
            and re.findall(r"\d", variant) == re.findall(r"\d", original))


class Stylist:
    """طلب واحد لـ Gemini يكفي: الصيغ تُحفظ في الذاكرة."""

    def __init__(self, settings, http):
        self.s, self.http = settings, http
        self.variants: dict[str, list[str]] = {}
        self.failures = 0

    async def _load(self):
        response = await self.http.post(
            URL.format(model=self.s.gemini_model),
            headers={"x-goog-api-key": self.s.gemini_key},
            json={"contents": [{"role": "user", "parts": [
                      {"text": PROMPT + json.dumps(PHRASES, ensure_ascii=False)}]}],
                  "generationConfig": {"responseMimeType": "application/json"}},
            timeout=45)
        response.raise_for_status()
        parts = response.json()["candidates"][0]["content"]["parts"]
        rows = json.loads("".join(p.get("text", "") for p in parts if not p.get("thought")))
        for phrase, row in zip(PHRASES, rows):
            good = [v.strip() for v in row if _safe(phrase, v)]
            if good:
                self.variants[phrase] = good

    async def style(self, text: str) -> str:
        if not self.variants and self.failures < 3:
            try:
                await self._load()
            except Exception as e:
                self.failures += 1
                log.warning("Gemini styling unavailable: %s", type(e).__name__)
        # مرور واحد: لا يُستبدل داخل نص سبق استبداله.
        pattern = "|".join(map(re.escape, sorted(self.variants, key=len, reverse=True)))
        if not pattern:
            return text
        return re.sub(pattern, lambda m: random.choice(self.variants[m.group()]), text)
