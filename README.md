# Yenmach n8n Automation

Hệ thống tự động đăng bài + reply comment + reply message Facebook cho fanpage **Yến Mạch Mỗi Sáng** (https://yenmachquakeroats.net), dùng n8n self-host + Google Sheets + GPT-4o-mini + Gemini Nano Banana.

> Đây là project triển khai cho 1 fanpage cụ thể. Pattern này có thể clone sang fanpage khác bằng cách đổi config trong `.env`.

## Tính năng

- **Auto Post**: 3 bài/ngày, tự gen ảnh (Gemini), post FB kèm caption + comment link blog
- **Reply Comment**: GPT-4o-mini auto reply comment trong 24h, skip spam, log vào sheet
- **Reply Message**: GPT-4o-mini auto reply inbox với product catalog real-time, anti-spam 5min/user

90 bài content giọng Hạnh (mẹ bỉm 32t Hà Nội) cho 1 tháng, 3 persona × 6 pillars cân bằng đều.

## Stack

- **n8n self-host** (Docker) - workflow engine
- **Google Sheets** - content database + log
- **Facebook Graph API v20.0** - post + comment + messenger
- **OpenAI GPT-4o-mini** - reply comment + tư vấn inbox
- **Google Gemini 2.5 Flash Image** (Nano Banana) - gen ảnh
- **Bash + curl + Python** - deploy script

## Cấu trúc repo

```
yenmach-repo/
├── README.md                 # File này
├── .env.example              # Template biến môi trường (copy → .env)
├── .gitignore                # Loại trừ secret
├── setup.sh                  # Wizard setup chạy đầu tiên
├── scripts/
│   ├── 01_deploy_autopost.sh         # Deploy workflow Auto Post (14 nodes)
│   ├── 02_deploy_replycomment.sh     # Deploy workflow Reply Comment (12 nodes)
│   └── 03_deploy_replymessage.sh     # Deploy workflow Reply Message (13 nodes)
├── content/
│   └── yenmach_90posts.tsv   # 90 bài content cho 1 tháng (3 persona × 6 pillar)
└── docs/
    └── lessons-learned.md    # Bug fix + pattern + input checklist cho fanpage mới
```

## Quick Start

### Yêu cầu

- bash, curl, python3
- Tài khoản n8n self-host (https://flow.n8n.ac.vn hoặc bản n8n riêng)
- 1 Facebook Page admin được
- 1 Google Sheet
- API key OpenAI + Google Gemini (có thể dùng credential shared trong n8n)

### Bước 1: Clone repo

```bash
git clone https://github.com/<your-username>/yenmach-n8n.git
cd yenmach-n8n
```

### Bước 2: Tạo credentials trong n8n

Trước khi chạy script, tạo trước 4 credentials trong n8n UI (Settings → Credentials):

1. **Facebook Graph API** — paste Page Access Token long-lived (60 ngày), scope:
   ```
   pages_show_list, pages_manage_posts, pages_read_engagement,
   pages_messaging, pages_messaging_subscriptions, pages_manage_engagement
   ```
   → Copy **credential ID** (dạng `xxxxxxxxxxxxxxxx`)

2. **Google Sheets OAuth2** — login Google account
3. **Google Gemini (PaLM) API** — paste API key
4. **OpenAI API** — paste API key

### Bước 3: Tạo Google Sheet

1. Tạo sheet mới, copy **Sheet ID** từ URL (`/spreadsheets/d/<ID>/edit`)
2. Tạo 3 tab:
   - `yenmach_post` — paste nội dung từ `content/yenmach_90posts.tsv` (Ctrl+A copy → paste vào A1)
   - `replied_comments` — header 7 cột:
     ```
     comment_id  comment_from  comment_message  reply_text  decision  post_id  replied_at
     ```
   - `replied_messages` — header 8 cột:
     ```
     message_id  user_id  user_name  message_text  reply_text  decision  conversation_id  replied_at
     ```

### Bước 4: Chạy setup wizard

```bash
bash setup.sh
```

Wizard sẽ:
1. Check prerequisites (bash, curl, python3)
2. Tạo `.env` từ `.env.example` (lần đầu)
3. → Mày mở `.env` điền giá trị thật rồi chạy lại
4. Validate `.env` và test n8n API
5. Hiện menu chọn deploy workflow

### Bước 5: Deploy workflow

Trong menu wizard chọn `5` (Deploy tất cả 3 workflow), hoặc chạy thủ công:

```bash
bash scripts/01_deploy_autopost.sh       # Deploy auto post
bash scripts/02_deploy_replycomment.sh   # Deploy reply comment
bash scripts/03_deploy_replymessage.sh   # Deploy reply message
```

Mỗi script in URL workflow sau khi deploy. Mở URL → bấm **Test Manual** → verify chạy ổn → bật **Active** để workflow tự chạy theo schedule.

## Schedule mặc định

| Workflow | Tần suất | Cron |
|---|---|---|
| Auto Post | 3 lần/ngày | 8h, 12h, 20h |
| Reply Comment | 5 phút/lần | `*/5 * * * *` |
| Reply Message | 3 phút/lần | `*/3 * * * *` |

Đổi schedule bằng cách sửa biến `CRON_SLOT_*` trong `.env`.

## Customize cho fanpage khác

Repo này tối ưu cho fanpage Yến Mạch nhưng pattern có thể clone:

1. Copy repo → đổi tên (`yenmach` → `<brand-mới>`)
2. Sửa `.env`:
   - `BRAND_NAME`, `BRAND_CONTEXT`, `WEBSITE_URL`
   - `FB_PAGE_ID`, `FB_CRED_ID`, `FB_CRED_NAME`
   - `SHEET_ID` + tên tab
3. Tạo TSV 90 bài mới theo persona riêng (xem template `content/yenmach_90posts.tsv`)
4. **VERIFY URL với sitemap site mới TRƯỚC khi gen TSV** (không gen URL từ trí nhớ — xem `docs/lessons-learned.md` section B)
5. Sửa GPT prompt trong `02_deploy_replycomment.sh` và `03_deploy_replymessage.sh` cho phù hợp brand mới (product catalog, tone)

## Bug fix đã biết

Xem `docs/lessons-learned.md` cho chi tiết. Tóm tắt:

- Bug #11: Google Sheets node v4.5 parse `=https://...` thành formula → dùng `{{ "https://..." + ... }}`
- Bug #12: FB Post output flat structure (`.post_id` ở root, không phải `.data[1].id`)
- Bug #13: Comment Link cần Query Parameter `message`, không phải Body
- Bug #14: Post FB cần Query Parameter `caption`, nếu thiếu bài chỉ có ảnh không có text
- Bug #15: User edit expression sai biến → silent fail. Fix preventive: pre-fill expression trong script

## Security

- **KHÔNG commit `.env`** — đã có trong `.gitignore`
- **Token FB long-lived** (60 ngày), không hardcode vào code
- **Nếu lộ token**: revoke tại https://business.facebook.com/settings/system-users → tạo lại → cập nhật `.env`
- **N8N API key** lưu trong password manager (Bitwarden/1Password)

## Chi phí vận hành

~500K VND/tháng cho 1 fanpage chạy đủ 3 flow:

- Gemini Nano Banana (gen 90 ảnh): ~$3.5
- GPT-4o-mini (reply comment + message): ~$1
- n8n self-host VPS: ~$5
- Domain + Cloudflare: free

## License

MIT — clone về xài thoải mái, không cần credit. Nếu sửa được bug mới thì PR ngược lại cho tao biết.

## Troubleshooting

| Lỗi | Fix |
|---|---|
| `Bad request - Object with ID 'undefined' does not exist` | Check expression node Comment Link, phải là `$('Post FB').item.json.post_id` |
| `The post is empty. Please enter a message to share` | Thiếu Query Parameter `message` ở node Comment Link |
| Cell sheet hiện `#ERROR!` thay vì URL | Field FB_POST_URL dùng `=https://...{{ }}` → đổi sang `{{ "https://..." + ... }}` |
| Bài lên FB không có caption | Thiếu Query Parameter `caption` ở node Post FB |
| Workflow không trigger schedule | Check `rule.interval[0]` phải có `minutesInterval` hoặc `cronExpression`, không để rỗng |
| FB token expired | Tạo Page Access Token long-lived 60 ngày, không dùng short-lived |

Bug khác xem `docs/lessons-learned.md` hoặc raise issue.
