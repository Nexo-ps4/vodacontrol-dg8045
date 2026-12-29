# سجل التحديثات / Changelog — Router Wizard

جميع التغييرات والتحديثات الرسمية لتطبيق **Router Wizard** (سابقاً VodaControl) — التحكم الذكي في **63 موديل راوتر** من **12 شركة عالمية**.  
All notable changes and official releases for **Router Wizard** (formerly VodaControl) — smart control for **63 router models** across **12 brands**.

> **روابط سريعة / Quick Links:**  
> [صفحة الإصدارات / Releases](https://github.com/Nexo-ps4/vodacontrol-dg8045/releases) · [تحميل RouterWizard APK (arm64)](https://github.com/Nexo-ps4/vodacontrol-dg8045/raw/main/apk/RouterWizard-arm64.apk) · [تحميل RouterWizard APK (arm32)](https://github.com/Nexo-ps4/vodacontrol-dg8045/raw/main/apk/RouterWizard-arm32.apk)

---

## [v3.3.0] — 2026-12-27 — TP-Link Archer AX72 Full Native Driver (63 Models)

### العربية
- **إضافة دعم أصلي كامل لراوتر TP-Link Archer AX72 (Wi-Fi 6 Dual-Band AX5400) — ليصل إجمالي الراوترات المدعومة إلى 63 موديلاً:**
  - **محرك اتصال أصلي (`TpLinkArcherClient`) لبروتوكول LuCI (`stok`):** يدعم جميع إصدارات التشفير لراوتر Archer AX72 تلقائياً (**AX72 Nested RSA-OAEP + SHA-256 + AES-128-CBC**، و**SG / CE RED HMAC-SHA256**، وإصدار **GDPR HTTPS 1.4.5+**، و**Classic LuCI**).
  - **اكتشاف تلقائي فوري:** يتعرف التطبيق على راوتر TP-Link Archer AX72 تلقائياً حتى في وضع «اكتشاف تلقائي»، كما يضبط العنوان الافتراضي (`192.168.0.1`) عند اختياره من القائمة.
  - **تحكم شامل:** قراءة حالة الراوتر والـ WAN وذاكرة النظام، قائمة الأجهزة المتصلة (سلكي + 2.4G + 5G + ضيف) مع سرعة السحب الحية، تعديل شبكات الواي فاي 2.4G و5G (الاسم، كلمة السر، الإخفاء، القناة، عرض القناة، قوة الإشارة، تشغيل/إيقاف)، حظر وفك حظر الأجهزة (Access Control Blacklist)، تعديل الـ DNS، وإعادة التشغيل.

### English
- **Added Full Native Driver for TP-Link Archer AX72 (Wi-Fi 6 AX5400 Dual-Band) — Total 63 Supported Routers:**
  - **Native `TpLinkArcherClient` LuCI (`stok`) Driver:** Automatically negotiates all Archer AX72 firmware crypto variants (**AX72 Nested RSA-OAEP + SHA-256 + AES-128-CBC**, **SG CLS L1 / EU CE RED HMAC-SHA256**, **GDPR HTTPS 1.4.5+ Plain-Form**, and **Classic LuCI**) backed by Android `javax.crypto` helpers in `MainActivity.kt`.
  - **Automatic Discovery:** `AutoRouterClient` probes TP-Link Archer LuCI concurrently in Auto mode and pre-fills default gateway `192.168.0.1` when selected from the catalog.
  - **Full Control:** Firmware/WAN/memory status, wired + 2.4G + 5G + guest clients with live speeds (`game_accelerator`), dual-band 2.4G/5G Wi-Fi SSID/password/channel/width/power/toggle, Access Control MAC block/unblock, DHCP DNS configuration, PPPoE reconnect, and reboot.

---

## [v3.2.10] — 2026-12-27 — ZTE H1601P V9 Full Control Polish (CBI QoS, Smart Modes, RF Radio, Dynamic WAN/MAC & Idle Re-Auth)

### العربية
- **إصلاح كامل للتحكم في راوتر Vodafone ZTE ZXHN H1601P V9 (إصدار 2026) بعد نجاح الدخول وقراءة الأجهزة:**
  - **إصلاح حفظ QoS والأوضاع الذكية (بدون خطأ `SessionTimeout`):** دعم صيغة CBI (`OBJ_QOSQB_ID.*`) في `qos_basic_m.lua` لتشغيل/إيقاف QoS وتطبيق أوضاع **Gaming (DSCP 46)** و**Streaming (DSCP 34)** و**Fair Share** و**Balanced** مباشرة على الراوتر، مع رسالة واضحة إذا حاول المستخدم تحديد سرعة قصوى غير متاحة في صلاحيات الحساب (`qosShaper`/`qosSpeed` غير مفعّلة في السوفتوير).
  - **إصلاح اكتشاف إعدادات القناة والتردد (`wlan_basicadconf_lua.lua`):** منع `wlan_basiconoff_lua.lua` من أخذ مكان `wlan_basicadconf_lua.lua` حتى تعمل إعدادات التردد والقناة وقوة الإشارة بدقة.
  - **تجديد الجلسة تلقائياً عند الخمول (`_postMenuData`):** عند انتهاء الجلسة بعد 5 دقائق خمول أثناء حفظ أي إعداد (واي فاي / DNS / QoS / حظر)، يعيد التطبيق تسجيل الدخول تلقائياً ويكمل الحفظ بدون خطأ `SessionTimeout`.
  - **تطبيع حقول CBI (`OBJ_*.`) واكتشاف تلقائي لتاجات WAN وفلتر الماك (`wlanAdvanced`).**

### English
- **ZTE ZXHN H1601P V9 (2026) Full Control & QoS Polish:**
  - **CBI QoS & Smart Modes Support (`qos_basic_m.lua`):** Normalized `OBJ_*.` CBI XML fields in `parseXmlObject`, added CBI-prefixed `OBJ_QOSQB_ID.*` POST support for `setQosEnabled`, and routed **Gaming (DSCP 46 / VLAN 6)**, **Streaming (DSCP 34 / VLAN 4)**, **Fair Share**, and **Balanced** Smart Modes through hardware DSCP/VLAN marking when `qosType`/`qosShaper`/`qosSpeed` return 404.
  - **Fixed `wlan_basicadconf_lua.lua` RF Discovery:** Prevented `wlan_basiconoff_lua.lua` from shadowing `wlan_basicadconf_lua.lua` for channel/bandwidth/tx-power configuration.
  - **Idle-Session Auto-Reauth on POST:** Automatically re-authenticates and retries when an idle session causes a `menuView` 404 during settings saves, while cleanly surfacing `RouterErrorCode.unsupported` for genuinely unsupported firmware views.
  - **Dynamic WAN & WLAN MAC Filter Tag Discovery:** Reads advertised `.lua` data tags from `dslWanStatus`, `ethWanStatus`, and `wlanAdvanced`.

---

## [v3.2.9] — 2026-12-26 — ZTE H1601P Post-Login Gate Handling (`login_preempt` / `login_changepwd`) & X-Ray Diagnostics

### العربية
- **دعم صفحات ما بعد الدخول لراوتر ZTE ZXHN H1601P (إصدار 2026) وباقي راوترات ZTE V9+:**
  - **تجاوز تلقائي لصفحة تعارض الجلسات (`login_preempt`):** عند وجود جلسة أخرى مفتوحة على الراوتر، يقوم التطبيق تلقائياً بإرسال طلب `login_preempt` (أو الضغط على `#Btn_apply` داخل WebView) لفتح الجلسة وقراءة الأجهزة والواي فاي مباشرة.
  - **تجاوز شاشة تغيير كلمة السر الافتراضية (`login_changepwd`):** عند الدخول بكلمة السر الافتراضية المكتوبة على ظهر الراوتر الجديد، يتخطى التطبيق الشاشة تلقائياً إذا كانت اختيارية (`changepwd_cancel`) أو يعرض رسالة واضحة ومباشرة إذا كان الراوتر يفرض تغييرها أول مرة عبر لوحة المتصفح.
  - **ضبط كوكي HTTPS (`_TESTCOOKIESUPPORT_HTTPS_`):** إرسال الكوكي الصحيح حسب البروتوكول (`https://` مقابل `http://`) بدون خلط.
  - **تشخيص X-Ray شامل:** تسجيل عنوان الصفحة ومعرّفات العناصر والنص الظاهر في `DISCOVER shell` وعند انتهاء مهلة WebView لتسريع تشخيص أي تخصيص من شركات الإنترنت.

### English
- **ZTE ZXHN H1601P (2026) & ZTE V9+ Post-Login Gate Handling:**
  - **Auto-Preempt Conflicting Sessions (`login_preempt`):** Automatically detects `preempt_sessid` on post-login `GET /` (both native HTTP and WebView) and completes the `login_preempt` handshake so `menuView`/`menuData` stop returning `404`/`SessionTimeout`.
  - **First-Login Default Password Gate (`login_changepwd`):** Automatically skips optional default-password prompts (`action=changepwd_cancel` / `#Btn_cancel`) and surfaces a clear bilingual prompt when firmware mandates changing the factory password first.
  - **HTTPS Cookie Hygiene:** Uses `_TESTCOOKIESUPPORT_HTTPS_=1` exclusively on HTTPS hosts and `_TESTCOOKIESUPPORT=1` on HTTP hosts.
  - **X-Ray Diagnostics:** Captures page title, element IDs, inputs, and visible body text snippets in both `DISCOVER shell` and WebView timeout logs.

---

## [v3.2.8] — 2026-12-26 — Off-Screen WebView Layout Fix, Faster Probes & Timeout Log Preservation

### العربية
- **إصلاح مهلة الاتصال (35 ثانية) وتسريع تسجيل الدخول عبر WebView على ZTE H188A:**
  - استبدال `View.INVISIBLE` وحجم `1×1` لـ WebView الخفي بنافذة حقيقية خارج الشاشة (`800×1200` بـ `alpha = 0`) وفحص CSS `display`/`visibility` على العناصر الأبوية حتى يتمكن WebView من كتابة البيانات والضغط على زر الدخول خلال ثوانٍ بدلاً من الانتظار حتى انتهاء المهلة.
  - تسريع فحص الجلسة (`_verifySessionLive` إلى 3 ثوانٍ) وتقليل مهلة WebView إلى 10 ثوانٍ ورفع مهلة الاتصال الإجمالية إلى 45 ثانية.
  - منع تعارض المهلة المنتهية (`_connectGeneration++`) من استبدال الجلسة بـ client منتهي الصلاحية أو مسح سجلات التشخيص، وضمان ظهور عنوان الراوتر `Host` وسجلات المحاولة الفاشلة بالكامل عند انتهاء المهلة.

### English
- **Fixed 35s Connection Timeout & Hidden WebView Layout Bug on ZTE H188A:**
  - Replaced `1x1` `View.INVISIBLE` hidden WebView with an off-screen `800x1200` (`alpha = 0`, `translationX = -10000`) viewport and ancestor-walking CSS `display`/`visibility` checks so WebView fills credentials and submits cleanly in seconds instead of hanging.
  - Tightened `_verifySessionLive` to 3s, WebView timeout to 10s, and raised overall connect timeout to 45s.
  - Fixed an orphaned-timeout race in `AppController._connectWithClient` (`_connectGeneration++` on error/timeout) that could overwrite `_client` with a disposed client and wipe `_lastAttemptLogs`, and ensured diagnostics always display `Host` and full failed-attempt logs.

---

## [v3.2.7] — 2026-12-26 — ZTE H188A WebView Login Fix & Live `menuTreeObj` Discovery

### العربية
- **إصلاح جذري لمشكلة الجلسة الفارغة (`0` أجهزة / `ZTE Home Gateway`) على راوتر ZTE H188A (`V2.1.1P9N3_VDF`):**
  - **إصلاح تسجيل الدخول عبر WebView المدمج:** كان WebView يكتشف `#template_page` أو `#LogOffLnk` المخفيين قبل كتابة كلمة المرور والضغط على زر الدخول ويعيد كوكي ما قبل الدخول! الآن يتحقق WebView من اختفاء حقل كلمة المرور (`!passVisible`) وظهور القائمة الرئيسية فعلياً (`isVis`) مع دعم كوكي `SID_HTTPS_`.
  - **إعادة أولوية التحول التلقائي إلى WebView:** عند فشل التحقق الحي من جلسة الـ HTTP المباشر (`_verifySessionLive`), يتحول التطبيق فوراً إلى تسجيل الدخول عبر WebView الحقيقي (مع مسح `_missingViews`) لاستخراج كوكي جلسة مصادق عليه 100%.
  - **قراءة `menuTreeObj` الحية من WebView وتنظيف أسماء القوائم:** استخراج مفاتيح `menuTreeObj` الفعلية مباشرة من JavaScript بعد دخول WebView ومنع فحص أسماء متغيرات JS الخاطئة (`WlanDeviceNum`، `wLanguage`، `AccessDeviceList`).

### English
- **Root-Cause Fix for Empty Session (`0` devices / `ZTE Home Gateway`) on ZTE H188A (`V2.1.1P9N3_VDF`):**
  - **Fixed Premature WebView Login Detection:** `MainActivity.kt` previously matched hidden pre-login `#template_page` / `#LogOffLnk` elements before typing credentials and clicking login. It now requires the password input to be hidden/absent (`!passVisible`) and menu elements visibly rendered (`isVis`), and detects `SID_HTTPS_`.
  - **Restored WebView Fallback Priority:** When native HTTP liveness check fails on ZTE V9+, the client now always runs the WebView fallback before falling back to `needRefresh`.
  - **Live `menuTreeObj` Extraction & Cleaner View Regex:** Captures live `menuTreeObj` keys from the authenticated WebView runtime and stops `extractMenuViewIds` from probing non-menu JS identifiers (`WlanDeviceNum`, `wLanguage`, `AccessDeviceList`).

---

## [v3.2.6] — 2026-12-26 — ZTE Login Fix (`SID_HTTPS_` Shell Acceptance) & Direct Homepage Lua Fallbacks

### العربية
- **إصلاح مشكلة عدم الدخول في `v3.2.5` على راوتر ZTE H188A (`https://192.168.1.1`):**
  - منع تخزين الصفحات المفقودة (`_missingViews`) أثناء فحص الجلسة في تسجيل الدخول، ومسح `_missingViews` مع كل محاولة دخول حتى لا يحجب فحص الجلسة على المحاولة التالية أو WebView.
  - قبول تسجيل الدخول فوراً عند تأكيد الراوتر (`login_need_refresh: true`) واستلام كوكي `SID_HTTPS_` وفتح الصفحة الرئيسية بدون نموذج الدخول (`loginForm=false`) دون حجب الدخول خطأً.
  - السماح باستدعاء `menuData` مباشرةً للبيانات الأساسية (`devmgr_statusmgr_lua.lua`، `dsl_interface_status_lua.lua`، `wan_internetstatus_lua.lua`) حتى لو أعادت صفحة `menuView` حالة `404`، مع استمرار إيقاف الـ `404` لصفحات QoS الاختيارية.
  - استخراج ملفات `.lua` المعلنة مباشرة داخل الصفحة الرئيسية `/` (مثل `accessdev_homepage_lua.lua` و`wlan_homepage_lua.lua`) واستخدامها كبديل مباشر لجلب الأجهزة وشبكات الواي فاي.
  - ترقية زر **"نسخ التشخيص"** في شاشة الدخول لنسخ التقرير الكامل (60 سطراً + ملخص الاكتشاف) بدلاً من 10 أسطر فقط.

### English
- **Fixed ZTE H188A (`https://192.168.1.1`) Login Regression from `v3.2.5`:**
  - Stopped `_verifySessionLive()` from poisoning `_missingViews` during login probes, and cleared `_missingViews` on every login/WebView attempt.
  - Accepts login immediately when ZTE returns `login_need_refresh: true` + `SID*` cookie + authenticated `/` shell (`loginForm=false`), preventing false rejection on variants with renamed `menuView` tags.
  - Allows direct `menuData` fetch after a 404 `menuView` for core status/DSL/WAN endpoints while keeping optional QoS/firewall 404 views short-circuited.
  - Extracts homepage `.lua` tags directly from `GET /` (`_shellLuaTags`, `accessdev_homepage_lua.lua`, `wlan_homepage_lua.lua`) as direct fallbacks for Wi-Fi and connected devices.
  - Upgraded `LoginScreen` "Copy Logs" button to export the full `buildDiagnosticsReport()` (60 lines + Discovery summary) instead of only 10 lines.

---

## [v3.2.5] — 2026-12-26 — ZTE 404 Short-Circuit, Set-Cookie Protection, Clean Re-Auth & Expanded Diagnostics

### العربية
- **إصلاحات مباشرة بناءً على سجلات التشخيص الفعلية لراوتر ZTE (`https://192.168.1.1`):**
  - **إيقاف طلبات `SessionTimeout` الناتجة عن صفحات `404 Not Found`:** اكتشاف صفحة ZTE المدمجة (`<title>404 Not Found</title>` / `tipLayer`) فوراً وعدم إرسال طلبات `menuData` بعدها، مع تخزين الصفحات غير المدعومة (`_missingViews`) لتسريع التحديث ومنع إرهاق الراوتر.
  - **إصلاح ترتيب وحماية كوكيز الجلسة (`SID_HTTPS_`) على أندرويد:** قراءة ترويسات `Set-Cookie` بترتيب الشبكة الأصلي (`getHeaderFieldKey`/`getHeaderField`) بدلاً من `headerFields` ومنع أي ترويسة حذف/انتهاء في نفس الرد من مسح `SID_HTTPS_` الجديد.
  - **تنظيف الجلسة المنتهية قبل إعادة الدخول (`_reauthenticate`):** مسح الكوكيز القديمة تلقائياً قبل إعادة المصادقة، ومنع الدخول لشاشة فارغة (`ZTE Home Gateway`) إذا لم يحتفظ الراوتر بجلسة نشطة.
  - **اكتشاف حقيقي لقائمة الراوتر (`menuTreeObj`):** استبدال طلب `?_type=menuTree` غير الموجود بقراءة شجرة القوائم الفعلية من الصفحة الرئيسية `/` و`homePage`.
  - **توافق أوسع مع حفظ التغييرات وإعادة التشغيل (`_postMenuData`):** إضافة بديل جلب `sess_token` جديد من `login_entry` عند رفض `_sessionTmpToken`، وإضافة بديل هيدر `Check` بنص `SHA-256` غير مشفّر للموديلات الشبيهة بـ H2640.
  - **توسيع تقرير التشخيص (`Diagnostics`):** إظهار ملخص الاكتشاف والمصادقة (`DISCOVER` / `DETECT` / `WEBVIEW`) في أعلى التقرير وزيادة السجلات المصدّرة إلى 60 سطراً (بدلاً من 25).

### English
- **Fixes Driven by Real ZTE Router Diagnostics (`https://192.168.1.1`):**
  - **404 `menuView` Short-Circuit & Caching:** Detects ZTE's HTTP 200 `<title>404 Not Found</title>` (`tipLayer`/`blackMask`) page immediately, skips all subsequent `menuData` calls that would fail with `SessionTimeout`, and caches unsupported views (`_missingViews`) per session.
  - **Android Wire-Order `Set-Cookie` Protection:** Reads `Set-Cookie` headers via indexed `getHeaderFieldKey`/`getHeaderField` in exact wire order and prevents `Max-Age=0` / deleted headers in the same response from wiping a newly issued `SID_HTTPS_` cookie.
  - **Clean Re-Authentication & Dead-Session Guard:** Clears stale expired cookies in `_reauthenticate()` before re-logging in, and blocks silently entering an empty `ZTE Home Gateway` dashboard on Android when session liveness verification fails.
  - **Real `menuTreeObj` Shell Discovery:** Replaced nonexistent `?_type=menuTree` probe with authenticated `/` shell & `homePage` menu discovery.
  - **Multi-Strategy ZTE `POST` Fallbacks (`_postMenuData`):** Automatically falls back to a fresh `login_entry` `sess_token` when `_sessionTmpToken` returns `SessionTimeout`, and supports plaintext `SHA-256` hex `Check` headers for H2640-family firmwares.
  - **Richer Diagnostics Export:** Surfaces `DISCOVER` / `DETECT` / `WEBVIEW` highlights and snapshot counts at the top of the report and expands exported logs from 25 to 60 entries.

---

## [v3.2.4] — 2026-12-26 — Full Audit Across All 14 ZTE Routers (V9+ Lua & Legacy GCH)

### العربية
- **مراجعة شاملة وإصلاح 7 مشاكل إضافية عبر جميع راوترات ZTE الـ 14 (الحديثة `V9+ Lua` والقديمة `GCH/Web`):**
  - **تشفير موحّد لحقول كلمات السر (`Shared-Key AES Batch`):** إضافة دالة `zteAesEncryptBatch` في الأندرويد بحيث يتم تشفير `ESSID` + `KeyPassphrase` عند حفظ الواي فاي و`Password` + `NewPassword` عند تغيير باسورد الراوتر بنفس مفتاح AES ومفتاح `encode` واحد (بدلاً من مفتاحين مختلفين كانا يتسببان في فشل فك تشفير أحد الحقلين على راوترات `H188A` / `H1601P` / `F670L` / `F680` / `H168N V3.5`).
  - **حماية مفتاح فك تشفير اسم الشبكة وكلمة السر (`ssidToken`):** حفظ قيمة `_sessionTmpToken` لحظة جلب بيانات الواي فاي مباشرةً حتى لا يتغير المفتاح أثناء فحص باقي صفحات الراوتر فيظهر `ESSID` أو كلمة السر مشوهة.
  - **إصلاح تسجيل الخروج على ZTE V9+ (`logout_entry`):** إرسال `_sessionTmpToken` الأحدث مع هيدر `Check` عند تسجيل الخروج لإغلاق الجلسة فعلياً على الراوتر ومنع رسالة `"System is busy / e_exceed_max_session"` عند الدخول التالي.
  - **تحديث التحقق من الجلسة النشطة (`_verifySessionLive`):** التحقق من صفحات H188A الفعلية (`localNetStatus` و`wlanConfig`) لمنع خطأ الجلسة الوهمي.
  - **إصلاحات شاملة لراوترات ZTE القديمة (`W300`, `H108N`, `H108N V2.5`, `H168N V3.1`, `H299N`, `F660`):**
    - دعم تسجيل الدخول المشفّر بـ `SHA-256(password + Frm_Loginchecktoken)` إلى جانب الدخول العادي بـ `Frm_Logintoken` مع اكتشاف القفل وتعارض الجلسات.
    - إضافة مهلة أمان `16 ثانية` لمنع تعليق "جاري الاتصال" أثناء تسجيل الدخول عبر WebView.
    - قراءة اسم شبكة الواي فاي الحقيقي من `/status_wlan_info_t.gch` (سواء من JavaScript أو جداول HTML) بدلاً من الاسم الافتراضي `ZTE_2.4G`.
    - تفعيل إعادة التشغيل المباشر (`IF_ACTION=devrestart`) لراوترات ZTE القديمة عبر `manager_dev_conf_t.gch`.
  - **تصحيح اسم الموديل الافتراضي:** عرض `ZTE Home Gateway` عند غياب `ModelName` بدلاً من كتابة `H1601P` خطأً على موديلات ZTE الأخرى، ومنع تكرار كلمة `ZTE ZTE`.

### English
- **Comprehensive Audit & 7 Additional Fixes Across All 14 ZTE Routers (8 `zteLuaV9` + 6 `zteLegacyWeb`):**
  - **Shared-Key AES Batch Encryption (`zteAesEncryptBatch`):** Native Kotlin batch encryptor encrypts multi-field ZTE V9+ writes (`ESSID` + `KeyPassphrase` in `updateWifiSsid`, and `Password` + `NewPassword` in `changeAdminPassword`) under a **single random `(cryptoKey, cryptoIv)`** and one RSA-wrapped `encode` parameter so firmware decrypts both fields cleanly, with automatic encryption/plaintext retry fallback.
  - **Captured `ssidToken` Snapshot for AES Decryption:** Captures `_sessionTmpToken` at the exact moment `ssidXml` is fetched so later view probes cannot overwrite the AES key used to decrypt `ESSID` and `KeyPassphrase`.
  - **Proper ZTE V9+ Session Release on Logout:** `logout()` now sends the fresh `_sessionTmpToken` + RSA `Check` header to `logout_entry`, preventing `"System is busy / e_exceed_max_session"` on subsequent logins.
  - **H188A-Aware Session Liveness Check:** `_verifySessionLive()` now checks H188A endpoints (`localNetStatus/accessdev_ssiddev_lua.lua` and `wlanConfig/wlan_wlanssidconf_lua.lua`).
  - **Legacy ZTE GCH/Web Fixes (`W300`, `H108N`, `H108N V2.5`, `H168N V3.1`, `H299N`, `F660`):**
    - Upgraded login to support salted `SHA-256(password + Frm_Loginchecktoken)` and plaintext `Frm_Logintoken`, plus lockout/session-busy detection.
    - Added 16s Dart timeout around headless WebView login to prevent hanging on "Connecting...".
    - Scrapes real Wi-Fi SSID from `/status_wlan_info_t.gch` (JS assignments, XML, and HTML tables) instead of showing placeholder `ZTE_2.4G`.
    - Implemented native `IF_ACTION=devrestart` reboot via `manager_dev_conf_t.gch`.
  - **Clean ZTE Model Naming:** Falls back to `ZTE Home Gateway` instead of hardcoding `ZTE ZXHN H1601P` and avoids duplicate `ZTE ZTE` prefixes.

---

## [v3.2.3] — 2026-12-26 — ZTE Password Save, SSID Display, DNS & Reboot Fixes

### العربية
- **إصلاح جذري لجميع طلبات الحفظ على راوترات ZTE (`_sessionTmpToken` + `Check`):**
  - إرسال الرمز المتجدد `_sessionTmpToken` القادم من صفحة الـ `menuView` مع كل عملية `POST` (بدلاً من `_sessionToken` القديم) مع إعادة المحاولة التلقائية بهيدر `Check` المشفر بـ RSA.
- **إصلاح عرض اسم شبكة الواي فاي (`ESSID`) بشكل صحيح:**
  - فك تشفير `ESSID` المشفر بـ AES في `<encode>`، وفك رموز XML الرقمية (`&#32;`، `&#45;`، `&#x..;`)، وإخفاء شبكات الضيوف المعطّلة (`AP2–AP4` و`AP6–AP8`).
- **إصلاح حفظ كلمة السر (كلمة سر الواي فاي + تذكر كلمة سر الدخول + تغيير باسورد الراوتر):**
  - حفظ كل حقول الـ AP الأصلية (Read-Modify-Write) مع تبديل تلقائي بين التشفير والنص الصريح عند الحاجة وتحديث الحقول فوراً في واجهة الواي فاي، وإصلاح استعادة كلمة مرور الدخول المحفوظة بعد تحميل `SharedPreferences`.
- **إصلاح إعادة تشغيل الراوتر (Reboot):**
  - اكتشاف صفحة `rebootAndReset` تلقائياً وإرسال `IF_ACTION=Restart` + `Btn_restart=` (مع بديل `DevRestart`) بالرمز المتجدد `_sessionTmpToken`.
- **إصلاح حفظ أي DNS على ZTE:**
  - تصحيح قيمة `DnsServerSource` المعكوسة (`0` للـ DNS اليدوي و`1` لـ ISP)، واكتشاف صفحة DHCP تلقائياً، وحفظ جميع حقول DHCP الأصلية للراوتر مع دعم `DNSServer1/2` و`DNSServers1/2`.

### English
- **Fixed All ZTE V9+ Write/Save Operations (`_sessionTmpToken` + RSA `Check`):**
  - Every `POST` now sends the fresh per-view `_sessionTmpToken` extracted from `menuView` (instead of the stale login `_sessionToken`) with automatic RSA `Check` header retry.
- **Fixed Wrong Wi-Fi Network Name (`ESSID`) Display:**
  - Decrypts AES-encoded `ESSID` fields, decodes decimal/hex XML entities (`&#32;`, `&#45;`, `&#x..;`), and filters out disabled ghost SSIDs (`AP2–AP4` / `AP6–AP8`).
- **Fixed Password Saving (Wi-Fi Password, Remember Login Password & Admin Password):**
  - Preserves raw AP/PSK fields on save with encrypted/plaintext auto-fallback, refreshes Wi-Fi form fields immediately after save, discovers account manager endpoints dynamically, and waits for `prefsLoaded` before locking LoginScreen credential restore.
- **Fixed ZTE Router Reboot:**
  - Discovers `rebootAndReset` view (with `devMgr`/`sysMgr` fallbacks) and sends `IF_ACTION=Restart` + `Btn_restart=` (with `DevRestart` fallback) signed with `_sessionTmpToken`.
- **Fixed Saving Custom DNS on ZTE:**
  - Fixed inverted `DnsServerSource` polarity (`0` = Manual DNS, `1` = ISP DNS), added dynamic DHCP view/tag discovery, and switched to full read-modify-write preserving all firmware DHCP fields (`DNSServer1/2` & `DNSServers1/2`).

---

## [v3.2.2] — 2026-12-26 — ZTE H188A (V2.1.1P9N3_VDF) Wi-Fi & Devices Auto-Discovery

### العربية
- **إصلاح ظهور الأجهزة المتصلة وإعدادات الواي فاي وحفظ التعديلات على راوتر ZTE H188A (`V2.1.1P9N3_VDF` وباقي إصدارات H188A/H288A):**
  - **محرك اكتشاف تلقائي لملفات Lua (`Dynamic menuView/Lua Discovery`):** يقرأ التطبيق أسماء صفحات الـ `menuView` وملفات الـ `.lua` المعلنة فعلياً داخل راوترك (مثل `accessdev_ssiddev_lua.lua`، `accessdev_homepage_lua.lua`، `wlan_wlanssidconf_lua.lua`، `wlanConfig`) ويستخدمها تلقائياً في القراءة وحفظ التغييرات دون ظهور خطأ `SessionTimeout`.
  - **تحديث قراءة الأجهزة المتصلة:** دعم كامل لهياكل XML الخاصة بـ H188A/H288A (`OBJ_ACCESSDEV_ID` و`OBJ_WLAN_AD_ID`) مع تمييز تلقائي لأجهزة `2.4 GHz` و `5 GHz` و `LAN` وجلب الأجهزة قبل فحوصات الجدار الناري/QoS الاختيارية.
  - **إصلاح عرض `nullM PHY`** في بطاقة تحديد السرعة بالشاشة الرئيسية لتظهر «السرعة الكاملة» بشكل نظيف.

### English
- **Fixed Missing Connected Devices, Wi-Fi Settings & `SessionTimeout` on ZTE H188A (`V2.1.1P9N3_VDF` & H288A):**
  - **Dynamic `menuView` → `.lua` Discovery Engine:** Inspects the router's own shell menu tree and `menuView` HTML to discover the exact advertised Lua endpoints (`accessdev_ssiddev_lua.lua`, `accessdev_homepage_lua.lua`, `wlan_wlanssidconf_lua.lua`, `wlanConfig`, etc.) and reuses them for both reads and writes without triggering `SessionTimeout`.
  - **Universal ZTE Device Parser:** Parses `OBJ_ACCESSDEV_ID`, `OBJ_WLAN_AD_ID`, and generic MAC-bearing `<Instance>` blocks with automatic 2.4G / 5G / LAN classification, fetched before optional firewall/QoS probes.
  - **Fixed `nullM PHY` label** on the Dashboard Quick Action tile.

---

## [v3.2.1] — 2026-12-26 — ZTE H188A Instant Connect & Anti-Hang Fix

### العربية
- **إصلاح جذري لمشكلة تعليق «جاري الاتصال...» على راوتر ZTE ZXHN H188A (وباقي راوترات ZTE):**
  - **فحص متوازي لـ `HTTP` و `HTTPS` معاً (`Parallel Probe`):** بدلاً من انتظار مهلة `HTTPS` (بورت 443 المغلق في H188A)، يتم فحص البروتوكولين بالتوازي وتمرير العنوان الأسرع (`http://192.168.1.1`) مباشرة لمشغل ZTE بدون إعادة الفحص.
  - **منع حلقة إعادة تسجيل الدخول أثناء جلب البيانات (`fetchAll`):** إيقاف إعادة المصادقة والـ WebView التلقائي عند طلب نقاط Lua الاختيارية غير الموجودة في H188A (مثل بعض نقاط QoS وفلتر المواقع) والتي كانت تسبب تعليقاً لعدة دقائق.
  - **حماية كاملة من التعليق + زر «إلغاء الاتصال»:** إضافة مهلة قصوى شاملة (`35` ثانية) للاتصال، وإنهاء فوري للـ WebView عند خطأ الشبكة (`onReceivedError`)، ودعم إطارات H188A/GCH، مع إظهار زر **«إلغاء الاتصال»** أثناء الاتصال وتصحيح تضمين سجلات التشخيص عند الفشل.

### English
- **Fixed ZTE ZXHN H188A Hanging Indefinitely on "Connecting...":**
  - **Parallel HTTP/HTTPS Fast-Probe:** Races `http://` and `https://` concurrently and forwards the live `baseUrl` straight into `ZteH1601pClient`, eliminating silent port-443 TCP timeouts on HTTP-only H188A routers.
  - **Eliminated `fetchAll()` Re-Auth / WebView Cascade:** Optional Lua tags not present on ZTE H188A (e.g., certain QoS / URL-filter tags) no longer trigger repeated `_reauthenticate()` + 22s WebView loops.
  - **Hard Anti-Hang Guards + Cancel Button:** Added a 35s overall connection timeout, Dart-side timeouts on native WebView/HTTP calls, immediate WebView `onReceivedError` abort, H188A frameset detection, a live **Cancel Connection** button on LoginScreen, and full diagnostics capture on failed attempts.

---

## [v3.2.0] — 2026-12-26 — Cleaner Login & About Screen

### العربية
- **تنظيف وتبسيط شاشة تسجيل الدخول:**
  - إزالة الشارة العلوية الثابتة (`ZTE H1601P • DG8045`) واستبدالها بزر **«حول»** بتصميم Material You.
  - إزالة أزرار الاختيار السريع المكررة أسفل قائمة الـ 62 راوتر (`اكتشاف تلقائي` / `ZTE H1601P` / `Huawei DG8045`) للاعتماد مباشرة على بطاقة اختيار الراوتر التلقائي الموحدة.
- **إضافة شاشة «عن التطبيق والمطور» (`AboutScreen`):**
  - متاحة مباشرة من الشريط العلوي لشاشة الدخول ومن تبويب الأدوات بتصميم Material You كامل.
  - تعرض ملخصاً واضحاً لمميزات **Router Wizard** ودعم الـ 62 موديل من 12 شركة، مع بطاقة المطور: **شريف حسن / Sherif Hassan** (مطور تطبيقات مصري) وروابط تواصل مباشرة إلى تيليجرام **`@Maroon8`** ومستودع المشروع على GitHub.

### English
- **Cleaner Login Screen:**
  - Removed the legacy `ZTE H1601P • DG8045` top badge and replaced it with a sleek Material You **About** button.
  - Removed the 3 redundant quick-select chips (`Auto Detect` / `ZTE H1601P` / `Huawei DG8045`) below the unified 62-router auto-detect selector card.
- **New Material You About & Developer Screen (`AboutScreen`):**
  - Accessible from both the Login top bar and the Tools tab.
  - Presents a concise overview of **Router Wizard** features and 62-router / 12-brand support alongside developer credits (**Sherif Hassan / شريف حسن** — Egyptian App Developer) with one-tap links to Telegram (**`@Maroon8`**) and the GitHub repository.

---

## [v3.1.0] — 2026-12-26 — Material You Design

### العربية
- **تحويل تصميم التطبيق بالكامل إلى Material You (Material 3 Dynamic Color):**
  - استخراج **ألوان خلفية الموبايل تلقائياً** على أندرويد 12 فأحدث (`Monet Dynamic Color`) عبر جسر Kotlin أصلي بدون أي تبعيات خارجية.
  - إضافة **لوحة اختيار ألوان Material You** في تبويب الأدوات: *ألوان الخلفية (تلقائي)*، *بنفسجي بيكسل*، *أحمر قرمزي*، *أخضر نعناعي*، *أزرق محيطي*، *كهرماني دافئ* — مع حفظ الاختيار وتحديث جميع الأسطح والبطاقات والأزرار والبطاقات الرئيسية فوراً.
  - تحديث جميع البطاقات (`26–28px`) وحقول الإدخال والقوائم المنبثقة وشريط التنقل السفلي (`Stadium Indicator`) ومفاتيح التبديل لتستخدم تدرجات الأسطح التونالية (`surfaceContainerLowest` / `Low` / `High` / `Highest`) في الوضع الليلي والنهاري مع الحفاظ على خط **Nizar_Cocon_Kurdish**.

### English
- **Full Material You (Material 3 Dynamic Color) Redesign:**
  - Native Android 12+ (API 31+) **Wallpaper Dynamic Color (Monet)** extraction via Kotlin `MainActivity` bridge with zero extra plugin bloat.
  - Interactive **Material You Color Palette** picker in Tools (*Wallpaper Dynamic*, *Pixel Indigo*, *Vivid Crimson*, *Mint Emerald*, *Ocean Sky*, *Sunset Gold*) with instant live theme updates and persistence.
  - Upgraded cards (`26–28px` corners), inputs, dialogs, bottom sheets, stadium-indicator `NavigationBar`, switches, and dynamic hero gradients to authentic Material 3 tonal surface container hierarchy in both Dark and Light modes while preserving the bundled **Nizar_Cocon_Kurdish** typography.

---

## [v3.0.0] — 2026-12-26 — Router Wizard Edition

### العربية
- **إعادة تسمية التطبيق رسمياً إلى `Router Wizard`:** تحديث اسم التطبيق على الأندرويد وداخل الواجهات العربية والإنجليزية وملفات الـ APK (`RouterWizard-arm64.apk` و `RouterWizard-arm32.apk`).
- **دعم كتالوج ضخم يضم 62 موديل راوتر من 12 شركة عالمية** مع نافذة بحث وتصفية حسب الشركة في شاشة تسجيل الدخول + تعبئة تلقائية للـ IP الافتراضي (`192.168.1.1` / `192.168.100.1`) وأسماء المستخدمين الافتراضية لكل شركة:
  - **ZTE (14 موديل):** `ZXHN H1601P`، `ZXV10 W300`، `ZXHN H108N`، `H108N V2.5`، `H168N V3.1`، `H168N V3.5`، `H188A`، `H188A V2`، `H188A V2.1`، `H188A V6`، `H299N`، `F660`، `F670L`، `F680`.
  - **Huawei (19 موديل):** `HG520b`، `HG520c`، `HG530`، `HG531 V1`، `HG531s V1`، `HG532e`، `HG532n`، `HG630 V2`، `HG633`، `HG658 V2`، `EchoLife DG8045`، `DN8245V`، `DN8245V-56`، `DG8245X6`، `EchoLife HG8145V5`، `HG8145X6-10`، `HG8245H`، `HG8245H5`، `HG8245V5`.
  - **Zyxel (4 موديلات):** `P-660HNU-T1`، `VMG3625-T20A`، `VMG3625-T50B`، `DX3301-T0` (مع دعم بروتوكول Zyxel DAL JSON).
  - **TP-Link (6 موديلات):** `TD-W8901N`، `TD-W8951ND`، `TD-W8961N`، `TD-W9950`، `TD-W9960`، `VN020-F3`.
  - **D-Link (8 موديلات):** `Etisalat 4Q2T`، `DSL-224`، `DSL-245GE`، `DSL-2640U`، `DSL-2730U`، `DSL-2740U`، `DSL-2750U`، `DSL-2790U`.
  - **Nokia (3 موديلات):** `G-140W-C`، `G-240W-C`، `G-1425G`.
  - **FiberHome (موديلان):** `HG6145D2`، `AN5506-02FG`.
  - **Tianyi / Greenpacket / Thomson / Technicolor / BeWan (6 موديلات):** `Tianyi TG7161U ONT`، `Greenpacket IL-410TD-A`، `Thomson TG585 v7`، `Thomson TG585 v8`، `Technicolor TG582n`، `BeWan iBox`.
- **محرك اتصال متعدد الشركات (`UniversalRouterClient`) + لوحة ويب مدمجة داخل التطبيق:**
  - توجيه تلقائي لراوترات ZTE Lua V9+ و Huawei ATP إلى المشغلات الكاملة، مع مشغل متعدد البروتوكولات (`Zyxel DAL JSON` + `Huawei ONT` + `ZTE GCH` + `HTTP Basic` + `WebView`).
  - زر **«فتح لوحة الراوتر الكاملة داخل التطبيق»** في تبويب الأدوات لفتح صفحة إعدادات أي راوتر مباشرة بدون مشاكل شهادات SSL.

### English
- **Rebranded App to `Router Wizard`:** Updated Android launcher name, in-app Arabic & English UI branding, diagnostics header, and APK filenames (`RouterWizard-arm64.apk` & `RouterWizard-arm32.apk`).
- **Expanded Support Catalog to 62 Router Models Across 12 Brands** with a searchable, brand-filtered model picker on Login that auto-fills default gateway IPs (`192.168.1.1` / `192.168.100.1`) and username presets:
  - **ZTE (14):** `ZXHN H1601P`, `ZXV10 W300`, `ZXHN H108N`, `H108N V2.5`, `H168N V3.1`, `H168N V3.5`, `H188A`, `H188A V2`, `H188A V2.1`, `H188A V6`, `H299N`, `F660`, `F670L`, `F680`.
  - **Huawei (19):** `HG520b`, `HG520c`, `HG530`, `HG531 V1`, `HG531s V1`, `HG532e`, `HG532n`, `HG630 V2`, `HG633`, `HG658 V2`, `EchoLife DG8045`, `DN8245V`, `DN8245V-56`, `DG8245X6`, `EchoLife HG8145V5`, `HG8145X6-10`, `HG8245H`, `HG8245H5`, `HG8245V5`.
  - **Zyxel (4):** `P-660HNU-T1`, `VMG3625-T20A`, `VMG3625-T50B`, `DX3301-T0` (including native Zyxel DAL JSON support).
  - **TP-Link (6):** `TD-W8901N`, `TD-W8951ND`, `TD-W8961N`, `TD-W9950`, `TD-W9960`, `VN020-F3`.
  - **D-Link (8):** `Etisalat 4Q2T`, `DSL-224`, `DSL-245GE`, `DSL-2640U`, `DSL-2730U`, `DSL-2740U`, `DSL-2750U`, `DSL-2790U`.
  - **Nokia (3):** `G-140W-C`, `G-240W-C`, `G-1425G`.
  - **FiberHome (2):** `HG6145D2`, `AN5506-02FG`.
  - **Tianyi / Greenpacket / Thomson / Technicolor / BeWan (6):** `Tianyi TG7161U ONT`, `Greenpacket IL-410TD-A`, `Thomson TG585 v7`, `Thomson TG585 v8`, `Technicolor TG582n`, `BeWan iBox`.
- **Multi-Vendor Engine (`UniversalRouterClient`) & Built-in In-App Router Web Panel:**
  - Automatically dispatches ZTE Lua V9+ and Huawei ATP models to full native drivers, and handles Zyxel DAL JSON, Huawei ONTs, ZTE Legacy, HTTP Basic, and WebView login for all other models.
  - Added **Open Full Router Web Admin Panel** inside Tools with automatic self-signed SSL bypass.

---

## [v2.4.0] — 2026-12-26

### العربية
- **قسم الرقابة الأبوية الكامل (Parental Controls):**
  - **درع حماية العائلة التلقائي (Family Safe Shield):** تفعيل فوري بضغطة واحدة لـ `AdGuard Family + AdBlock` أو `Cloudflare Family` أو `OpenDNS FamilyShield` لحجب المواقع الإباحية والضارة والإعلانات على كل أجهزة البيت.
  - **قواعد وجداول الوقت لكل جهاز/طفل:** تحديد أيام الأسبوع بدقة (مع اختصار أيام الدراسة الأحد–الخميس أو كل الأيام)، وجدول ساعات النوم والمذاكرة (قوالب جاهزة: *وقت النوم 22:00–07:00*، *وقت المذاكرة 16:00–20:00*، *طوال اليوم 24/7*، أو وقت مخصص)، ومفتاح تشغيل/إيقاف فوري لكل قاعدة.
  - **حظر أو السماح بمواقع محددة لكل جهاز (`URL0..URL9`):** دعم وضع **إيقاف الإنترنت** أو **القائمة السوداء (حظر مواقع)** أو **القائمة البيضاء (السماح بمواقع الدراسة فقط)** بحد أقصى 10 مواقع لكل قاعدة، مع أزرار سريعة لـ TikTok / YouTube / Facebook / Instagram / Snapchat / Roblox.
  - **حظر المواقع على الشبكة بالكامل (Global Website Blocker):** حظر وإلغاء حظر أي موقع على مستوى الراوتر بالكامل (`OBJ_FWURL_ID` على ZTE ZXHN H1601P).
  - إضافة اختصارات مباشرة للرقابة الأبوية وجودة الخدمة QoS في **لوحة التحكم الرئيسية** وتبويب **الأجهزة**.

### English
- **Complete Parental Controls Suite:**
  - **Family Safe Shield (1-Tap Auto Adult & Ad Blocker):** Instant chips for `AdGuard Family + AdBlock`, `Cloudflare Family`, and `OpenDNS FamilyShield` across all home devices.
  - **Per-Device Parental Rules & Bedtime/Study Schedules:** Exact Day-of-Week bitmask selector (Sun–Sat + *School Days Sun–Thu* / *Every Day*), quick schedule presets (*Bedtime 22:00–07:00*, *Study 16:00–20:00*, *All Day 24/7*), custom start/end time pickers, and instant enable/pause switches.
  - **Per-Device Website Filtering (`URL0..URL9`):** Supports **Pause Internet (`NotAllowed`)**, **Block Websites (`BlackList`)**, and **Allow Only Sites (`WhiteList`)** with up to 10 domains per rule plus 1-tap chips for TikTok, YouTube, Facebook, Instagram, Snapchat, and Roblox.
  - **Global Network Website Blocker (`OBJ_FWURL_ID`):** Add/remove network-wide blocked domains on ZTE ZXHN H1601P.
  - Added direct **Parental Controls** and **QoS & Modes** quick launchers on both the **Dashboard** and **Devices** tab.

---

## [v2.3.1] — 2026-12-26

### العربية
- **اكتشاف امتلاء جلسات ZTE مبكراً (`e_exceed_max_session`):** قراءة رسالة `System is busy` من `GET login_entry` قبل إرسال بيانات الدخول، لتجنب استهلاك محاولات دخول خاطئة والتسبب في قفل 120 ثانية، مع عرض توجيه عربي واضح بإغلاق المتصفح أو إعادة تشغيل الراوتر.
- **منع التكبير التلقائي لكلمة المرور:** تعطيل `autocorrect` و `enableSuggestions` و `textCapitalization` في حقول اسم المستخدم وكلمة المرور لمنع كيبورد الأندرويد من تغيير حالة الحروف الحساسة (مثل تحويل `k` إلى `K`).

### English
- **Early ZTE Max-Session Detection (`e_exceed_max_session`):** Detects `System is busy, please reboot the device and re-login.` on `GET login_entry` before submitting credentials, preventing wasted login attempts and 120-second lockouts.
- **Case-Sensitive Login Fields:** Disabled keyboard auto-capitalization, autocorrect, and suggestions on username and password inputs so Android keyboards never alter case-sensitive router passwords.

---

## [v2.3.0] — 2026-12-26

### العربية
- **إصلاح جذري لتسجيل الدخول واستقرار الجلسة على ZTE ZXHN H1601P:**
  - إضافة كوكي `_TESTCOOKIESUPPORT=1` المطلوب من سوفت وير ZTE V9+ لمنع انتهاء الجلسة الفوري (`SessionTimeout`).
  - فك ترميز JavaScript hex (`\xHH`) في `_sessionTOKEN` و `_sessionTmpToken`.
  - التحقق من استجابة بيانات الراوتر الفعلية بعد الدخول وتشديد اكتشاف نجاح تسجيل الدخول في WebView.
  - إعادة تسجيل دخول تلقائية عند انقطاع الجلسة، وإضافة بطاقة **نسخ سجل التشخيص** بضغطة واحدة في الرئيسية عند غياب البيانات.
- **منظومة QoS وتحديد السرعة الكاملة (8 مميزات):**
  - التحكم في جودة الخدمة **QoS** (تشغيل/إيقاف + عرض خوارزمية الجدولة `SP` / `WFQ` / `WRR`).
  - **تحديد سرعة Download و Upload لكل جهاز** (بالميجابايت/ثانية) من نافذة «السرعة والأولوية» على كارت كل جهاز.
  - **إعطاء أولوية لجهاز معين** (عالية High / عادية Normal / منخفضة Low) مع قائمة اختيار سريعة للجهاز صاحب الأولوية.
  - **وضع الألعاب (Gaming Mode):** جدولة صارمة `SP` وأولوية قصوى (`DSCP EF 46` + `UDP` + `TCP ACK`) لتقليل التأخير والـ Ping.
  - **وضع البث والفيديو (Streaming Mode):** جدولة `WFQ` وأولوية للبث (`DSCP AF41 34`) لمشاهدة فيديو مستقرة بدون تقطيع.
  - **توزيع السرعة بين الأجهزة (Fair Share):** تقسيم سرعة الخط تلقائياً بالتساوي على كل الأجهزة المتصلة.
  - **الوضع المتوازن (Balanced):** استعادة الإعدادات الافتراضية.
  - **تحديد سرعة قصوى للشبكة بالكامل (Global Max Speed Cap):** شريط تحكم واختصارات سريعة لتحديد السقف الكلي للراوتر وتوفير الباقة.
- **مراقبة استهلاك البيانات + إنذار الأجهزة الجديدة + تاريخ الإضافة:**
  - بطاقة **الأكثر استهلاكاً للإنترنت** بترتيب تنازلي + شريط استهلاك لكل جهاز (`↓ / ↑`) + مراقبة حية كل 6 ثوانٍ بالسرعة اللحظية (`KB/s` / `Mbps`).
  - **إنذار فوري عند دخول جهاز جديد على الشبكة:** صوت تنبيه واهتزاز + نافذة تحذير فورية (حظر فوري / وثوق) + شارة `جديد` حمراء وعداد على تبويب الأجهزة.
  - حفظ وعرض **تاريخ وساعة الإضافة (أول ظهور)** لكل جهاز على الشبكة.

### English
- **ZTE ZXHN H1601P Login & Session Persistence Fix:**
  - Enforced `_TESTCOOKIESUPPORT=1` cookie required by ZTE V9+ firmware to prevent immediate `SessionTimeout`.
  - Added JavaScript `\xHH` hex escape decoding for `_sessionTOKEN` and `_sessionTmpToken`.
  - Tightened Android WebView login verification, added concurrency-safe automatic re-authentication, and added a 1-tap **Copy Diagnostics** troubleshooting card on the Dashboard.
- **Complete QoS & Speed Control Suite (8 Features):**
  - Master **QoS Engine** toggle with live scheduler badge (`SP` / `WFQ` / `WRR`).
  - **Per-device Download & Upload speed caps (Mbps)** and **Device Priority** (High / Normal / Low) via a dedicated bottom sheet on every device card.
  - **Gaming Mode** (`SP` + DSCP EF 46 + UDP/TCP ACK for low latency), **Streaming Mode** (`WFQ` + DSCP AF41 34 for smooth video), **Fair Bandwidth Split** (auto-divides total bandwidth evenly across active devices), and **Balanced Mode**.
  - **Priority Device selector** and **Global Network Maximum Speed Cap** slider & presets.
- **Data Usage Monitor, Live Speed, Intruder Alarm & First-Seen Date:**
  - **Top Data Consumers** ranked card with per-device `↓ / ↑` totals and a 6-second Live Speed monitor (`KB/s` / `Mbps`).
  - **New Device Intruder Alarm** (native Android ringtone/tone + vibration + instant popup dialog with Block/Trust actions + red unread tab badge).
  - Persisted **First-Seen Date & Time** (`Added: YYYY-MM-DD HH:mm`) on every device card.

---

## [v2.1.0] — 2026-12-25

### العربية
- **تخصيص تردد 2.4 GHz أو 5 GHz لكل جهاز:** أزرار اختيار مباشرة على كارت كل جهاز واي فاي (`2.4G فقط` / `5G فقط` / `الترددين معاً`) عبر فلتر الـ MAC لكل شبكة SSID على راوتر ZTE ZXHN H1601P.
- إضافة اختبارات شاملة لتبديل تردد كل جهاز والتأكد من عدم تعارضه مع الحظر الكلي.

### English
- **Per-Device 2.4 GHz / 5 GHz Band Lock:** Direct selector pills (`2.4G Only` / `5G Only` / `Both Bands`) on wireless device cards using ZTE per-SSID WLAN MAC Filter rules (`wlan_macfilteraclpolicy_lua.lua` & `wlan_macfilterrule_lua.lua`).
- Added unit and widget tests verifying band lock transitions without conflicting with full device blocking.

---

## [v2.0.1] — 2026-12-25

### العربية
- **دمج خط `Nizar_Cocon_Kurdish` بالكامل داخل التطبيق (أوفلاين):** أوزان Light و Regular و Bold لتصميم عربي وإنجليزي عصري ومتناسق.
- **إصلاح كامل للغة العربية واتجاه RTL:** تفعيل `android:supportsRtl="true"` وإصلاح ربط `ar_EG` / `en_US` مع `Directionality` صريحة ومفتاح تبديل لغة بعرض كامل.

### English
- **Bundled `Nizar_Cocon_Kurdish` Offline Font Family:** Embedded Light, Regular, and Bold TrueType fonts across both Arabic and English themes.
- **Arabic Locale & RTL Fix:** Enabled `android:supportsRtl="true"`, fixed `localeResolutionCallback` (`ar_EG`/`en_US`), enforced explicit `Directionality`, and upgraded the language toggle UI.

---

## [v2.0.0] — 2026-12-25

### العربية
- **دعم موحد لراوتر ZTE ZXHN H1601P (Wi-Fi 6 ثنائي التردد) + Huawei DG8045 في تطبيق واحد:**
  - اكتشاف تلقائي لموديل الراوتر مع إمكانية الاختيار اليدوي من شاشة تسجيل الدخول.
  - محرك كامل لبروتوكول ZTE Lua/XML V9+ مع دعم تشفير `AES-256-CBC` و `RSA-2048` أصلي على الأندرويد.
  - دعم كامل لقنوات الـ 5 GHz (`36..161`) وعرض القناة `80 MHz` وإدارة شبكتي 2.4G و 5G.

### English
- **Unified Dual-Router Support (ZTE ZXHN H1601P Wi-Fi 6 + Huawei DG8045):**
  - Added automatic router model detection (`AutoRouterClient`) plus manual model chips on the login screen.
  - Built full ZTE Lua/XML V9+ driver (`ZteH1601pClient`) with native Android `AES-256-CBC` and `RSA-2048` crypto support.
  - Added Dual-Band 5 GHz channel (`36..161`) and `80 MHz` width management.

---

## [v1.0.4] — 2026-12-25

### العربية
- **التحويل السريع بين 2.4 GHz و 5 GHz:** بطاقة تحويل فوري في تبويب الواي فاي (`2.4G فقط` / `5G فقط` / `الترددين معاً`).
- **محدد سرعة الإنترنت الفوري لتوفير الباقة:** واجهة بارزة لاختيار السرعة من `1` إلى `54 Mbps` أو السرعة الكاملة بضغطة واحدة.
- **إصلاح حفظ DNS على Huawei DG8045:** تمرير حقل `dnsmode` المطلوب من سوفت وير فودافون لضمان اعتماد الـ DNS المخصص.

### English
- **2.4 GHz ↔ 5 GHz Band Switcher:** Prominent one-tap radio band switcher on the Wi-Fi tab.
- **Prominent Instant Internet Speed Limiter:** Dedicated Data Saver card with 1–54 Mbps and Unlimited presets plus an instant Apply button.
- **Huawei DG8045 DNS Fix:** Added required `dnsmode` payload field so custom DNS profiles persist reliably.

---

## [v1.0.3] — 2026-12-25

### العربية
- **دخول عبر Android WebView الخفي (Headless WebView Login):** دعم تلقائي لصفحات الدخول المخصصة من فودافون كبديل فوري عند اختلاف تشفير السوفت وير.
- **اكتشاف سريع يبدأ بـ HTTPS أولاً:** تقليل وقت الانتظار على الراوترات التي تحجب منفذ 80 وتعمل عبر HTTPS فقط.

### English
- **Headless Android WebView Login Fallback:** Automatically executes the router's native JavaScript login flow in a hidden 1×1 WebView and extracts session cookies & CSRF tokens when ISP firmware uses custom login hashing.
- **HTTPS-First Discovery:** Probes HTTPS before HTTP to eliminate 20-second timeouts on port-80-blocked routers.

---

## [v1.0.2] — 2026-12-25

### العربية
- **دعم بروتوكول Huawei SCRAM-SHA-256:** إضافة مصادقة `user_login_nonce` → `user_login_proof` لنسخ سوفت وير Huawei DG8045 الأحدث مع بديل تلقائي للنسخ الأقدم.

### English
- **Huawei SCRAM-SHA-256 Authentication:** Added full `user_login_nonce` → `user_login_proof` login flow for newer Vodafone DG8045 firmwares alongside dual legacy SHA-256 fallback.

---

## [v1.0.1] — 2026-12-25

### العربية
- **جسر HTTP أصلي على أندرويد يدعم شهادات TLS القديمة والربط المباشر بشبكة الواي فاي:** حل مشاكل فشل الاتصال بالراوتر المحلي عند تفعيل بيانات الهاتف أو استخدام شهادات SSL قديمة.
- **سجل تشخيص الاتصال (Login Diagnostics):** إظهار تفاصيل الطلبات والأكواد في شاشة الدخول مع زر نسخ سريع.
- إصلاح تخطيط شريط التطبيق (AppBar) وتجربة الاستخدام.

### English
- **Native Android Legacy-TLS & Wi-Fi-Bound HTTP Bridge:** Binds router requests directly to the active Wi-Fi network and supports legacy self-signed router TLS certificates.
- **Login Diagnostics Panel:** Added expandable API trace & copy button directly on the login screen.
- Fixed AppBar layout alignment.

---

## [v1.0.0] — 2026-12-25

### العربية
- **الإصدار الأولي من VodaControl:** تطبيق أندرويد عصري بألوان **Vivid** (وضع ليلي ونهاري) وباللغتين **العربية والإنجليزية** للتحكم في راوتر **Vodafone Huawei DG8045**:
  - لوحة التحكم الرئيسية وجودة خط الـ VDSL (السرعة، الـ SNR Margin، والـ Attenuation).
  - إدارة الأجهزة المتصلة (حظر/فك حظر، جدولة ساعات السماح، وحظر MAC يدوي).
  - إعدادات الواي فاي (تغيير الاسم والباسورد، إخفاء الشبكة، عزل الأجهزة، القناة، وقوة الإشارة).
  - بروفايلات DNS الجاهزة (Cloudflare / AdGuard / Google / OpenDNS) وتجديد الـ IP عبر PPPoE.
  - إعادة تشغيل الراوتر، تغيير باسورد الأدمن، ووضع التجربة التفاعلي (Demo Mode).

### English
- **Initial Release of VodaControl:** Modern Vivid Dark/Light bilingual (**Arabic / English**) Flutter Android app for **Vodafone Huawei DG8045**:
  - Dashboard & VDSL line health metrics (sync rates, max rates, SNR Margin, Attenuation).
  - Connected devices management (1-tap block/unblock, daily access schedules, manual MAC blocking).
  - Wi-Fi management (SSID, password, hidden mode, client isolation, channel, TX power).
  - 1-tap DNS presets (Cloudflare, AdGuard, Google, OpenDNS) & PPPoE IP renewal.
  - Router reboot, admin password change, and offline interactive Demo Mode.
