# VodaControl — Huawei DG8045 (Vodafone)

تطبيق أندرويد عصري بألوان **Vivid** ودعم كامل للغتين **العربية (RTL)** و**الإنجليزية (LTR)** للتحكم الشامل في راوتر **Vodafone Huawei DG8045** (وكذلك HG630 V2 / HG633).

Modern Vivid Bilingual (**Arabic / English**) Android controller app for **Vodafone Huawei DG8045** VDSL routers.

## المميزات / Features
- **لوحة التحكم وجودة الخط (Dashboard & DSL Health)**: سرعة التحميل والرفع الحالية مقابل أقصى سرعة للخط، وتقييم تلقائي لجودة الخط (SNR Margin & Attenuation) مع نصائح واضحة.
- **إدارة الأجهزة والحظر (Devices & Access Rules)**: عرض كل الأجهزة المتصلة والـ RSSI، حظر/فك حظر بضغطة واحدة، وجدولة ساعات السماح بالإنترنت يومياً، وحظر أي MAC يدوياً.
- **الواي فاي وتحديد السرعة (Wi-Fi & Speed Limiter)**: تشغيل/إيقاف الواي فاي، تعديل الاسم والباسورد، إخفاء الشبكة، عزل الأجهزة، **تحديد سرعة الواي فاي لتوفير الباقة** (1–54 Mbps + السرعة الكاملة)، وقوة الإشارة والقناة.
- **الشبكة والـ DNS (Network & DNS)**: بروفايلات DNS جاهزة بضغطة واحدة (Cloudflare، حماية العائلة، AdGuard مانع الإعلانات، Google DNS، OpenDNS، أو مخصص) + تجديد الـ IP عبر PPPoE Reconnect.
- **الأدوات والتشخيص (Tools & Diagnostics)**: إعادة تشغيل الراوتر، تغيير باسورد صفحة الراوتر، وضع التجربة (Demo Mode)، وسجل API Logs للتشخيص.

## التحميل والتثبيت / Download & Install
حمّل ملف `VodaControl-DG8045.apk` من قسم **Releases** وثبّته مباشرة على هاتفك الأندرويد.

## البناء من الكود / Build from Source
```bash
flutter pub get
flutter test
flutter build apk --release
```
