# Router Wizard — Material You Multi-Router Controller (63+ Models)

تطبيق أندرويد بتصميم **Material You (Material 3 Dynamic Color)** يتكيف تلقائياً مع ألوان خلفية الموبايل (أندرويد 12+) مع خط **Nizar_Cocon_Kurdish** ودعم كامل للغتين **العربية (RTL)** و**الإنجليزية (LTR)** للتحكم الشامل في **63 موديل راوتر** من **12 شركة** (ZTE · Huawei · Zyxel · TP-Link · D-Link · Nokia · FiberHome · Tianyi · Greenpacket · Thomson · Technicolor · BeWan).

Modern **Material You (Material 3 Dynamic Color)** bilingual (**Arabic / English**) Android router controller supporting **63 router models** across **12 brands** with Android 12+ Wallpaper Dynamic Colors, QoS & Speed Control, Parental Controls, Data Usage Monitor, Intruder Alarm, and Built-in Web Admin Panel.

---

## التحميل المباشر للأندرويد / Direct APK Download (v3.3.0)
- **أغلب الهواتف الحديثة (`arm64-v8a` — موصى به):** [RouterWizard-arm64.apk](https://github.com/Nexo-ps4/vodacontrol-dg8045/raw/main/apk/RouterWizard-arm64.apk)
- **الهواتف الأقدم (`armeabi-v7a`):** [RouterWizard-arm32.apk](https://github.com/Nexo-ps4/vodacontrol-dg8045/raw/main/apk/RouterWizard-arm32.apk)
- **سجل التحديثات الكامل (عربي + إنجليزي):** [CHANGELOG.md](./CHANGELOG.md) · [All Releases](https://github.com/Nexo-ps4/vodacontrol-dg8045/releases)
- **المطور / Developer:** **شريف حسن / Sherif Hassan** (مطور تطبيقات مصري • Egyptian App Developer) — Telegram: [@Maroon8](https://t.me/Maroon8)

---

## الراوترات المدعومة (63 موديل / 12 شركة) — Supported Routers
- **ZTE (14):** ZXHN H1601P, ZXV10 W300, ZXHN H108N, ZXHN H108N V2.5, ZXHN H168N V3.1, ZXHN H168N V3.5, ZXHN H188A, ZXHN H188A V2, ZXHN H188A V2.1, ZXHN H188A V6, ZXHN H299N, ZXHN F660, ZXHN F670L, ZXHN F680
- **Huawei (19):** HG520b, HG520c, HG530, HG531 V1, HG531s V1, HG532e, HG532n, HG630 V2, HG633, HG658 V2, EchoLife DG8045, DN8245V, DN8245V-56, DG8245X6, EchoLife HG8145V5, EchoLife HG8145X6-10, EchoLife HG8245H, EchoLife HG8245H5, EchoLife HG8245V5
- **Zyxel (4):** P-660HNU-T1, VMG3625-T20A, VMG3625-T50B, DX3301-T0
- **TP-Link (7):** Archer AX72, TD-W8901N, TD-W8951ND, TD-W8961N, TD-W9950, TD-W9960, VN020-F3
- **D-Link (8):** Etisalat 4Q2T, DSL-224, DSL-245GE, DSL-2640U, DSL-2730U, DSL-2740U, DSL-2750U, DSL-2790U
- **Nokia (3):** G-140W-C, G-240W-C, G-1425G
- **FiberHome (2):** HG6145D2, AN5506-02FG
- **Tianyi (1):** TG7161U ONT
- **Greenpacket (1):** IL-410TD-A
- **Thomson (2):** TG585 v7, TG585 v8
- **Technicolor (1):** TG582n
- **BeWan (1):** iBox

---

## المميزات الرئيسية / Key Features
- **الرقابة الأبوية الكاملة (Parental Controls):** درع حماية العائلة التلقائي (AdGuard/Cloudflare/OpenDNS Family)، جداول وقت النوم والمذاكرة بأيام الأسبوع، حظر مواقع محددة لكل جهاز (`URL0..URL9`) أو للشبكة بالكامل.
- **منظومة QoS وتحديد السرعة الكاملة (QoS & Speed Manager):** تحديد سرعة Download/Upload وأولوية لكل جهاز، أوضاع **Gaming / Streaming / Fair Share / Balanced**، اختيار الجهاز صاحب الأولوية، والحد الأقصى للشبكة بالكامل.
- **إدارة الأجهزة، استهلاك البيانات، والإنذار:** بطاقة **الأكثر استهلاكاً للإنترنت** مع مراقبة حية كل 6 ثوانٍ، **إنذار فوري** عند اتصال أي جهاز غريب + حفظ **تاريخ وساعة الإضافة**، وتخصيص تردد **2.4/5 GHz لكل جهاز**.
- **الواي فاي والـ DNS ولوحة الراوتر المدمجة:** التحويل بين 2.4G و 5G، محدد سرعة الواي فاي لتوفير الباقة، بروفايلات DNS بضغطة واحدة، وفتح **لوحة الراوتر الكاملة داخل التطبيق** بدون أخطاء شهادة SSL.

---

## البناء من الكود / Build from Source
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```
