# VodaControl — ZTE ZXHN H1601P (Wi-Fi 6) & Huawei DG8045

تطبيق أندرويد عصري بألوان **Vivid** وخط **Nizar_Cocon_Kurdish** ودعم كامل للغتين **العربية (RTL)** و**الإنجليزية (LTR)** للتحكم الشامل في راوترات فودافون مصر **ZTE ZXHN H1601P (Wi-Fi 6)** و **Huawei DG8045** في تطبيق واحد مع اكتشاف تلقائي للموديل.

Modern Vivid Bilingual (**Arabic / English**) Android controller app for Vodafone Egypt **ZTE ZXHN H1601P (Wi-Fi 6 Dual-Band)** & **Huawei DG8045** VDSL2 routers.

---

## التحميل المباشر للأندرويد / Direct APK Download (v2.4.0)
- **أغلب الهواتف الحديثة (`arm64-v8a` — موصى به):** [VodaControl-DG8045-arm64.apk (19.6 MB)](https://github.com/Nexo-ps4/vodacontrol-dg8045/raw/main/apk/VodaControl-DG8045-arm64.apk)
- **الهواتف الأقدم (`armeabi-v7a`):** [VodaControl-DG8045-arm32.apk (17.5 MB)](https://github.com/Nexo-ps4/vodacontrol-dg8045/raw/main/apk/VodaControl-DG8045-arm32.apk)
- **سجل التحديثات الكامل (عربي + إنجليزي):** [CHANGELOG.md](./CHANGELOG.md) · [All Releases](https://github.com/Nexo-ps4/vodacontrol-dg8045/releases)

### طريقة التثبيت / Installation
1. حمّل ملف **VodaControl-DG8045-arm64.apk** على هاتفك الأندرويد.
2. افتح الملف واسمح بالتثبيت من مصادر غير معروفة (*Install unknown apps*).
3. اتصل بواي فاي الراوتر وسجّل الدخول ببيانات صفحة الراوتر (`vodafone` أو `admin` + كلمة المرور المكتوبة خلف الراوتر بحروفها الدقيقة) — أو جرّب **وضع التجربة (Demo Mode)** أولاً.

---

## المميزات الرئيسية / Key Features
- **الرقابة الأبوية الكاملة (Parental Controls):** درع حماية العائلة التلقائي (حجب الإباحية والإعلانات بضغطة واحدة)، جداول وقت النوم والمذاكرة بأيام الأسبوع لكل جهاز، حظر مواقع محددة لكل جهاز (`URL0..URL9`) أو للشبكة بالكامل، ووضع القائمة السوداء والبيضاء.
- **لوحة التحكم وجودة الخط (Dashboard & VDSL Health):** سرعة التحميل والرفع الحالية مقابل أقصى سرعة للخط، وتقييم تلقائي لجودة الخط (`SNR Margin` & `Attenuation`) مع تشخيص فوري للاتصال.
- **إدارة الأجهزة، استهلاك البيانات، والإنذار (Devices, Usage & Intruder Alarm):**
  - بطاقة **الأكثر استهلاكاً للإنترنت** مع مراقبة حية كل 6 ثوانٍ (`↓ / ↑` + `KB/s` / `Mbps`).
  - **إنذار فوري (صوت + اهتزاز + نافذة تحذير)** عند اتصال أي جهاز جديد غير معروف + حفظ **تاريخ وساعة الإضافة**.
  - تخصيص تردد **2.4 GHz أو 5 GHz لكل جهاز**، حظر/فك حظر بضغطة واحدة، وجدولة أوقات السماح.
- **منظومة QoS وتحديد السرعة الكاملة (QoS & Speed Manager):**
  - تحديد سرعة **Download** و **Upload** وأولوية (**High / Normal / Low**) لكل جهاز على حدة.
  - 4 أوضاع ذكية: **Gaming Mode** (تقليل التأخير)، **Streaming Mode** (فيديو مستقر)، **Fair Share** (توزيع السرعة بالتساوي)، و **Balanced**.
  - اختيار جهاز صاحب أولوية قصوى + **تحديد سرعة قصوى للشبكة بالكامل** + مفتاح تشغيل QoS الرئيسي.
- **الواي فاي وتوفير الباقة (Wi-Fi 6 Dual-Band & Speed Limiter):** التحويل الفوري بين 2.4G و 5G، تعديل الاسم والباسورد، إخفاء الشبكة، عزل الأجهزة، وقنوات الـ 5GHz وعرض `80 MHz`.
- **الشبكة والـ DNS والأدوات (Network, DNS & Tools):** بروفايلات DNS بضغطة واحدة (Cloudflare / AdGuard / Family Safe / Google / OpenDNS)، تجديد الـ IP عبر PPPoE، إعادة تشغيل الراوتر، وتغيير باسورد الأدمن.

---

## البناء من الكود / Build from Source
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```
