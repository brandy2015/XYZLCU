<div align="center">

# XYZLCU

**محرك تحكم محلي سريع يعمل في الخلفية لنظام macOS (واجهة سطر أوامر + MCP + وكيل شريط القوائم)**

[![Release](https://img.shields.io/badge/release-v1.1.4-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <strong>العربية</strong>
</p>

</div>

---

<div dir="rtl">

يتيح **XYZLCU** للطرفية أو لأي عميل يدعم بروتوكول Model Context Protocol (MCP) — مثل **Codex** أو **Claude** أو **Cursor** — قراءة نافذة macOS محددة والتحكم بها في الخلفية بينما تواصل استخدام الفأرة ولوحة المفاتيح بحرية في تطبيق آخر. يتطلب **macOS 13+** (معمارية موحدة `arm64` + `x86_64`).

## معاينة الواجهة — `XYZLCU.app` (v1.1.4)

يضم مركز التحكم المعاد تصميمه **XYZLCU** في شريط القوائم نافذة **فحص الجاهزية** الأصلية بنظام البطاقات، وفحصاً غير متطفل للأذونات واتصال MCP، وتسجيل Codex MCP بنقرة واحدة، وقياس زمن الاستجابة المباشر، ودعماً كاملاً لـ **12 لغة أصلية** (بما في ذلك التخطيط العربي الكامل من اليمين إلى اليسار RTL) مع التبديل الفوري من شريط القوائم.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="فحص جاهزية XYZLCU (العربية RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — تخطيط كامل من اليمين إلى اليسار</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — فحص الجاهزية والإعداد بنقرة واحدة</sub>
    </td>
  </tr>
</table>

## القدرات الأساسية

| المجال | أبرز المزايا |
| --- | --- |
| **الخدمة المقيمة والدفعات** | خدمة مقيمة (`xyzlcu serve`)، وتنفيذ دفعي للأوامر (`batch`)، و5 ملفات سرعة (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **التحكم في الخلفية** | أوامر `type` و`key` و`click` و`scroll --background` دون نقل النافذة للمقدمة عبر واجهات تسهيلات الاستخدام، مع خيار `--unminimize-restore`. |
| **التعرف الضوئي المحلي OCR** | محرك Apple Vision OCR على الجهاز (`ocr` و`find --ocr` و`click --ocr`) دون أي اعتماد سحابي. |
| **جسر DOM للمتصفح** | جسر `dom` اختياري لمتصفحات Chrome/Electron (عبر CDP المحلي) وSafari JavaScript عند التفعيل الصريح. |
| **الأمان والعناصر المرئية** | طبقات مرئية مخفية عن تسجيل الشاشة (`sharingType = .none`)، وإيقاف فوري عند تحريك الفأرة الفعلية، وإيقاف طارئ بالضغط المزدوج على Esc، وقاطع الحلقات، ووضع القراءة فقط `guide`، وقائمة السماح `session-scope` وحماية الحافظة، و`screenshot --private`، وقياس زمن الاستجابة من 6 مراحل. |
| **التحكم الموحد بالهواتف** | أمر `xyzlcu mobile` لتوحيد التحكم في iOS Simulator (`simctl`) وAndroid (`adb`) مع دعم `batch`. |
| **تطبيق XYZLCU.app** | نافذة جاهزية جديدة بالكامل: إرشاد بنقرة واحدة لأذونات تسهيلات الاستخدام وتسجيل الشاشة، وإظهار في Finder، وفحص تلقائي كل 1.5 ثانية، وزر إعادة تشغيل بعد منح تسجيل الشاشة، واستئناف فوري بعد الإيقاف الطارئ، وتسجيل Codex MCP بنقرة واحدة مع نسخة احتياطية ونسخ JSON. |
| **توطين بـ 12 لغة** | دعم أصلي كامل لـ `en` و`zh-Hans` و`zh-Hant` و`ja` و`ko` و`de` و`fr` و`es` و`pt-BR` و`it` و`ru` و`ar` (مع RTL كامل) وتبديل فوري دون إعادة تشغيل. |
| **تكامل MCP** | يوفر `xyzlcu-core mcp` عدد 44 أداة stdio عبر 3 إصدارات بروتوكول، بينما يفحص `xyzlcu doctor --mcp` البرنامج الأساسي والمصافحة و`focus_status` وتسجيل العميل. |
| **مراقبة التحديثات والترقية بنقرة واحدة** | يراقب `XYZLCU.app` إصدارات GitHub تلقائياً (بعد 15 ثانية من التشغيل وكل 6 ساعات، قابل للتبديل) ويدعم الترقية بنقرة واحدة من شريط القوائم ونافذة الجاهزية وCLI (`xyzlcu update` / `xyzlcu upgrade`) مع التحقق الصارم من SHA-256 وتوقيع Developer ID (`9GZYHL8TWB`). |

## البدء السريع

### 1. التثبيت أو الترقية (الإصدار `v1.1.4`)

قم بتنزيل `xyzlcu-v1.1.4-macos-universal.zip` و`SHA256SUMS` من [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4):

</div>

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.4-macos-universal.zip
cd xyzlcu-v1.1.4-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

ملف ZIP الخاص بالإصدار هو الحزمة الكاملة: يتضمن `xyzlcu` و`xyzlcu-core` وتطبيق شريط القوائم الكامل والشامل `XYZLCU.app` (موقّع بشهادة Developer ID Application، الفريق 9GZYHL8TWB) إضافة إلى `install.sh`. يقوم `./install.sh` بتثبيت `~/.local/bin/xyzlcu` + `xyzlcu-core` و`/Applications/XYZLCU.app` معًا، ويحذف `/Applications/XYZLCU Agent.app` القديم ويشغّل تطبيق شريط القوائم. لا حاجة إلى البناء باستخدام Swift/Xcode على جهاز Mac الهدف.

<div dir="rtl">

### 2. البناء من الشيفرة المصدرية

</div>

```sh
./build.sh --install
xyzlcu --version
```

<div dir="rtl">

### 3. تثبيت `/Applications/XYZLCU.app` (توقيع محلي ثابت)

</div>

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

<div dir="rtl">

### 4. ربط MCP والتحقق من الجاهزية

</div>

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

<div dir="rtl">

## الوثائق

- [دليل البدء السريع للوكلاء](../AGENT_QUICKSTART.md) · [دليل المستخدم](../USER_GUIDE.md)
- [مركز تحكم XYZLCU](../../Integrations/AgentControlCenter/README.md)
- [تشخيص MCP Doctor](../validation/MCP_DOCTOR.md) · [سجل التغييرات](../../CHANGELOG.md) · [الأمان](../../SECURITY.md)

</div>
