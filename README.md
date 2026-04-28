<div align="center">

# 🌾 Socialflow — Yenmach Automation

**Auto-post Facebook fanpage + AI reply comments & messenger với n8n self-host**

![n8n](https://img.shields.io/badge/n8n-self--host-EA4B71?logo=n8n&logoColor=white)
![Bash](https://img.shields.io/badge/Bash-5.0+-4EAA25?logo=gnubash&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.8+-3776AB?logo=python&logoColor=white)
![OpenAI](https://img.shields.io/badge/OpenAI-GPT--4o--mini-412991?logo=openai&logoColor=white)
![Google Gemini](https://img.shields.io/badge/Gemini-2.5_Flash-4285F4?logo=google&logoColor=white)
![Facebook](https://img.shields.io/badge/Facebook-Graph_API_v20-1877F2?logo=facebook&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-yellow)
![Status](https://img.shields.io/badge/Status-Production-success)

[Quick Start](#-quick-start) •
[Architecture](#-architecture) •
[Customize](#-customize-cho-fanpage-khác) •
[Troubleshooting](#-troubleshooting)

</div>

---

## ✨ Highlights

- 🤖 **Auto Post** 3 bài/ngày — Gemini gen ảnh, post FB với caption + comment link
- 💬 **Auto Reply Comment** mỗi 5 phút — GPT-4o-mini phản hồi trong 24h, skip spam
- 📨 **Auto Reply Inbox** mỗi 3 phút — GPT tư vấn với product catalog real-time, anti-spam 5min/user
- 📊 **90 bài content sẵn cho 1 tháng** — giọng Hạnh (mẹ bỉm 32t), 3 persona × 6 pillars cân bằng
- ⏱ **Deploy 10 phút** — 1 lệnh `bash setup.sh` từ clone repo đến workflow live
- 🔐 **Zero secret in code** — `.env` template, KHÔNG commit credentials

> Hệ thống đang vận hành cho fanpage **Yến Mạch Mỗi Sáng** ([yenmachquakeroats.net](https://yenmachquakeroats.net)). Pattern có thể clone sang fanpage khác bằng cách đổi `.env`.

---

## 📑 Table of Contents

- [Architecture](#-architecture)
- [Stack](#-stack)
- [Cấu trúc repo](#-cấu-trúc-repo)
- [Quick Start](#-quick-start)
- [Schedule mặc định](#-schedule-mặc-định)
- [Customize cho fanpage khác](#-customize-cho-fanpage-khác)
- [Bug fix đã biết](#-bug-fix-đã-biết)
- [Security](#-security)
- [Chi phí vận hành](#-chi-phí-vận-hành)
- [Troubleshooting](#-troubleshooting)
- [License](#-license)

---

## 🏗 Architecture

```
┌─────────────────┐     ┌──────────────┐     ┌─────────────────┐
│  Google Sheet   │◄────│   n8n flow   │────►│  Facebook Page  │
│  90 bài content │     │  (3 workflow)│     │   yenmach.net   │
└─────────────────┘     └──────┬───────┘     └─────────────────┘
                               │
                  ┌────────────┼────────────┐
                  ▼            ▼            ▼
           ┌──────────┐  ┌──────────┐  ┌──────────┐
           │  Gemini  │  │   GPT    │  │ FB Graph │
           │  ảnh AI  │  │ reply AI │  │  API v20 │
           └──────────┘  └──────────┘  └──────────┘
```

**3 workflow chạy song song:**

| Workflow | Trigger | Nodes | Tần suất |
|---|---|---|---|
| `01_autopost` | Cron 8h/12h/20h | 14 | 3 lần/ngày |
| `02_replycomment` | Schedule */5min | 12 | mỗi 5 phút |
| `03_replymessage` | Schedule */3min | 13 | mỗi 3 phút |

---

## 🛠 Stack

- **[n8n](https://n8n.io)** self-host (Docker) — workflow engine
- **Google Sheets** — content database + log replied
- **Facebook Graph API v20.0** — post + comment + messenger
- **OpenAI GPT-4o-mini** — reply comment + tư vấn inbox
- **Google Gemini 2.5 Flash Image** (Nano Banana) — gen ảnh post
- **Bash + curl + Python** — deploy script

---

## 📁 Cấu trúc repo

```
socialflow/
├── README.md                          # File này
├── .env.example                       # Template biến môi trường
├── .gitignore                         # Loại trừ secret
├── setup.sh                           # Wizard setup tương tác
│
├── scripts/
│   ├── 01_deploy_autopost.sh          # Deploy workflow Auto Post
│   ├── 02_deploy_replycomment.sh      # Deploy workflow Reply Comment
│   └── 03_deploy_replymessage.sh      # Deploy workflow Reply Message
│
├── content/
│   └── yenmach_90posts.tsv            # 90 bài content/tháng (15 cột TSV)
│
└── docs/
    └── lessons-learned.md             # Bug fix #11-#15 + input checklist
```

---

## 🚀 Quick Start

### Yêu cầu

- `bash`, `curl`, `python3` (Mac/Linux có sẵn)
- Tài khoản n8n self-host (URL có dạng `https://flow.<domain>.com`)
- 1 Facebook Page admin được + Page Access Token long-lived
- 1 Google Sheet
- API key OpenAI + Google Gemini

### Bước 1: Clone repo

```bash
git clone https://github.com/tunguyendg/socialflow.git
cd socialflow
```

### Bước 2: Tạo credentials trong n8n

Vào n8n UI → **Settings → Credentials → Add credential**, tạo trước 4 credentials:

1. **Facebook Graph API** — paste Page Access Token long-lived (60 ngày), scope:
   ```
   pages_show_list, pages_manage_posts, pages_read_engagement,
   pages_messaging, pages_messaging_subscriptions, pages_manage_engagement
   ```
   → Copy **credential ID** (chuỗi 16 ký tự)

2. **Google Sheets OAuth2** — login Google account
3. **Google Gemini (PaLM) API** — paste API key
4. **OpenAI API** — paste API key

### Bước 3: Tạo Google Sheet

1. Tạo sheet mới, copy **Sheet ID** từ URL (`/spreadsheets/d/<ID>/edit`)
2. Tạo 3 tab:

   **Tab `yenmach_post`** — paste nội dung từ `content/yenmach_90posts.tsv`

   **Tab `replied_comments`** — header 7 cột:
   ```
   comment_id  comment_from  comment_message  reply_text  decision  post_id  replied_at
   ```

   **Tab `replied_messages`** — header 8 cột:
   ```
   message_id  user_id  user_name  message_text  reply_text  decision  conversation_id  replied_at
   ```

### Bước 4: Chạy setup wizard

```bash
bash setup.sh
```

Wizard sẽ:
1. ✅ Check prerequisites (`bash`, `curl`, `python3`)
2. ✅ Tạo `.env` từ `.env.example` (lần đầu)
3. ⏸ → Mày mở `.env` điền giá trị thật rồi chạy lại
4. ✅ Validate `.env` và test n8n API
5. ✅ Hiện menu chọn deploy workflow

### Bước 5: Deploy workflow

Trong menu wizard chọn `5` (Deploy tất cả 3), hoặc thủ công:

```bash
bash scripts/01_deploy_autopost.sh       # Auto post
bash scripts/02_deploy_replycomment.sh   # Reply comment
bash scripts/03_deploy_replymessage.sh   # Reply message
```

Mỗi script in URL workflow sau khi deploy. Mở URL → bấm **Test Manual** → verify ổn → bật **Active** để workflow tự chạy.

---

## ⏱ Schedule mặc định

| Workflow | Tần suất | Cron |
|---|---|---|
| Auto Post | 3 lần/ngày | `0 8 * * *`, `0 12 * * *`, `0 20 * * *` |
| Reply Comment | 5 phút/lần | `*/5 * * * *` |
| Reply Message | 3 phút/lần | `*/3 * * * *` |

Đổi schedule qua biến `CRON_SLOT_*` trong `.env`.

---

## 🎨 Customize cho fanpage khác

Repo này tối ưu cho fanpage Yến Mạch nhưng pattern có thể clone:

1. **Sửa `.env`**:
   ```bash
   BRAND_NAME="Tên Brand Mới"
   BRAND_CONTEXT="Mô tả ngắn brand"
   WEBSITE_URL="https://yourbrand.com"
   FB_PAGE_ID="..."
   FB_CRED_ID="..."
   FB_CRED_NAME="YourBrand"
   SHEET_ID="..."
   ```

2. **Tạo TSV 90 bài mới** theo persona riêng (xem template `content/yenmach_90posts.tsv`)

3. ⚠️ **VERIFY URL với sitemap site mới TRƯỚC khi gen TSV** — KHÔNG gen URL từ trí nhớ. Xem `docs/lessons-learned.md` section B.

4. **Sửa GPT prompt** trong `02_deploy_replycomment.sh` và `03_deploy_replymessage.sh` cho phù hợp brand mới (product catalog, tone).

---

## 🐛 Bug fix đã biết

Xem [`docs/lessons-learned.md`](docs/lessons-learned.md) cho chi tiết. Tóm tắt:

| # | Bug | Fix |
|---|---|---|
| 11 | Sheets v4.5 parse `=https://...` thành formula | Dùng `{{ "https://..." + ... }}` |
| 12 | FB Post output flat structure | `.post_id` ở root, không phải `.data[1].id` |
| 13 | Comment Link cần Query Parameter | Add option → Query Parameters → `message` |
| 14 | Post FB cần Query Parameter `caption` | Tương tự bug 13 với field `caption` |
| 15 | User edit expression sai biến → silent fail | Pre-fill expression trong script `.sh` |

---

## 🔐 Security

- ❌ **KHÔNG commit `.env`** — đã có trong `.gitignore`
- ✅ **Token FB long-lived** (60 ngày), không hardcode vào code
- ⚠️ **Nếu lộ token**: revoke tại [business.facebook.com/settings/system-users](https://business.facebook.com/settings/system-users) → tạo lại → cập nhật `.env`
- 🔒 **N8N API key** lưu trong password manager (Bitwarden/1Password)

---

## 💰 Chi phí vận hành

**~250K VND/tháng** cho 1 fanpage chạy đủ 3 flow:

| Item | Cost/tháng |
|---|---|
| Gemini Nano Banana (90 ảnh) | ~$3.5 |
| GPT-4o-mini (reply comment + message) | ~$1 |
| n8n self-host VPS | ~$5 |
| Domain + Cloudflare | $0 (free) |
| **Total** | **~$10 (~250K VND)** |

---

## 🔧 Troubleshooting

| Lỗi | Fix |
|---|---|
| `Bad request - Object with ID 'undefined' does not exist` | Check expression node Comment Link, phải là `$('Post FB').item.json.post_id` |
| `The post is empty. Please enter a message to share` | Thiếu Query Parameter `message` ở node Comment Link |
| Cell sheet hiện `#ERROR!` thay vì URL | Field FB_POST_URL dùng `=https://...{{ }}` → đổi sang `{{ "https://..." + ... }}` |
| Bài lên FB không có caption | Thiếu Query Parameter `caption` ở node Post FB |
| Workflow không trigger schedule | `rule.interval[0]` phải có `minutesInterval` hoặc `cronExpression`, không để rỗng |
| FB token expired | Tạo Page Access Token long-lived 60 ngày, không dùng short-lived |

Bug khác xem [`docs/lessons-learned.md`](docs/lessons-learned.md) hoặc [open issue](https://github.com/tunguyendg/socialflow/issues).

---

## 📜 License

MIT — clone về xài thoải mái, không cần credit. Nếu sửa được bug mới thì PR ngược lại để tao biết.

---

<div align="center">

**Built with ❤️ for Vietnamese fanpage owners**

⭐ Star repo nếu thấy hữu ích!

</div>
