# 06 — Yenmach Project (Learnings + Pattern)

Site: https://yenmachquakeroats.net | Persona: Hạnh, mẹ bỉm 32t Hà Nội | Deployed: 27/04/2026

Project này khác 5 fanpage cũ ở chỗ: dùng **n8n Google Sheets node v4.5** (mới hơn) + **content tone Hạnh đầy đủ dấu Việt** + **affiliate Quaker Oats Shopee Mall**. Quá trình deploy phát hiện nhiều bug mới chưa có trong `04_bugs.md`, đã ghi lại bên dưới.

---

## A. INPUT CHECKLIST cho site mới

Khi user yêu cầu "build flow cho site X", PHẢI có đủ 7 nhóm thông tin sau, KHÔNG được build khi thiếu — sẽ phát sinh lỗi 404 link, sai persona, hoặc workflow fail:

### A1. Site & content
- [ ] **Site URL** (production, có https)
- [ ] **Sitemap URL** (thường `/wp-sitemap.xml` hoặc `/sitemap.xml`) — BẮT BUỘC để verify URL trong cột `COMMENT_LINK` không 404
- [ ] **Persona writer**: tên, tuổi, nghề, hoàn cảnh, location, story arc (kiểu Hạnh: "32t mẹ bỉm Hà Nội, kế toán, sau sinh tăng 14kg giảm 8kg trong 4 tháng nhờ overnight oats")
- [ ] **Tone rules — CẤM**: liệt kê phrase/ký tự cấm (em-dash `—`, "Tuyệt vời", "đỉnh cao", "Bạn có biết", "Trong cuộc sống hiện đại", "Chúng tôi"…)
- [ ] **Tone rules — BẮT BUỘC**: xưng hô (tôi/mình), số liệu cụ thể (X kg trong Y tháng, Zg/ngày), chi tiết đời thường

### A2. Product/affiliate
- [ ] **Top 5-6 sản phẩm** (tên + giá + đặc điểm + URL aff/blog) cho GPT inbox tư vấn
- [ ] **Sàn aff** (Shopee Mall, Lazada, TikTok Shop) + format link (Accesstrade, shorten.asia)

### A3. Schedule & persona mix
- [ ] **3 slot/ngày** (ví dụ 8h/12h/20h hoặc 6h/13h/19h)
- [ ] **3 persona × 30 bài** (ví dụ yenmach: mebim_giamcan / vanphong_eatclean / mebim_chobe)
- [ ] **6 pillars cân bằng** (curiosity_hook, educational, pain_point, myth_busting, product, emotional_support — 15 bài/pillar)

### A4. Facebook Page
- [ ] **FB Page ID** (15-20 chữ số, lấy từ Page → About → Page transparency)
- [ ] **Tên Page** (để nhúng vào caption nếu cần)

### A5. n8n Credentials (BẮT BUỘC user tự tạo trong n8n trước, paste ID)
- [ ] **N8N_API_KEY** (JWT, lấy từ n8n Settings → API)
- [ ] **FB Cred ID** (dạng `Ek3RuCPYmF9ZSI45`, sau khi tạo credential FB Graph API trong n8n với long-lived Page Token có scope `pages_show_list`, `pages_manage_posts`, `pages_read_engagement`, `pages_messaging`, `pages_manage_engagement`)
- [ ] **FB Cred Name** (mặc định trùng tên page, ví dụ "Yenmach")

### A6. Google Sheets
- [ ] **Sheet ID** (từ URL `/spreadsheets/d/<ID>/edit`)
- [ ] **3 tab tên**: `<site>_post`, `replied_comments`, `replied_messages`
- [ ] User sẽ tự tạo 2 tab replied trước khi active workflow

### A7. CTA phong cách comment (nếu khác mặc định)
- [ ] CTA template (mặc định: `{CTA từ sheet} 👇\n{COMMENT_LINK}`) — pattern tự nhiên hơn link trống

---

## B. TSV WORKFLOW — Bắt buộc verify URL với sitemap

### B1. Quy trình gen TSV (KHÔNG được skip step verify)

```
1. Đọc input A1-A7
2. Fetch sitemap → extract list URL thật (post + page)
3. Phân nhóm URL theo intent: pillar (giảm cân/giảm cân-cho-bé/ăn-dặm…), 
   review SP, recipe, comparison
4. Gen 90 row content theo 3 persona × 6 pillars
5. Map mỗi row.TOPIC → URL phù hợp nhất từ sitemap (VERIFY URL TỒN TẠI)
6. Distribute URL: max 14 lần/URL, dùng tối thiểu 20 URL unique
7. Output TSV 15 cột với SCHEDULE_DATE bắt đầu từ ngày deploy
8. Self-check: 0 em-dash, 0 forbidden phrase, 0 URL 404
```

**Fail case đã gặp ở yenmach (KHÔNG LẶP LẠI):**
- Tao gen URL theo guess pattern (`/cach-bao-quan-yen-mach/`) trong khi site thật là `/bao-quan-yen-mach/` → 9 URL sai, ảnh hưởng 50/90 row → 404 hết khi user click
- Sau phải fetch sitemap fix sau khi đã deploy → user thấy bug rồi mới fix → mất uy tín

**Rule cứng**: KHÔNG GEN URL TỪ TRÍ NHỚ. Phải fetch sitemap → match TOPIC → verify exists → gen.

### B2. Schema TSV chuẩn 15 cột

```
STT  PILLAR  PERSONA  TOPIC  HOOK  BODY  CTA
IMAGE_PROMPT  IMAGE_STYLE  COMMENT_LINK  HASHTAG
SCHEDULE_DATE  SCHEDULE_SLOT  STATUS  FB_POST_URL
```

### B3. Build script dùng Python double-quote (đã có ở 04_bugs.md #1, vẫn dùng)

```python
# -*- coding: utf-8 -*-
POSTS = [
    {"hook": "Tôi 'từng' nghĩ vậy.", "body": "..."},  # OK
    # KHÔNG: {'hook': "Tôi 'từng' nghĩ vậy.", ...}  # SyntaxError với apostrophe
]
csv.writer(f, delimiter="\t", quoting=csv.QUOTE_MINIMAL)
```

### B4. Distribution check sau khi gen

Sau khi gen TSV PHẢI tự run check:
```bash
# Pillar = 15/pillar, Persona = 30/persona
# Forbidden chars = 0
# URLs match sitemap = 100%
# Max URL repeat <= 14 (90/6.5)
```

---

## C. BUG FIX KỸ THUẬT MỚI (chưa có trong 04_bugs.md)

### Bug #11: Google Sheets node v4.5 parse formula với value bắt đầu bằng `=`

**Symptom**: Cell hiện `#ERROR!`, formula bar hiện `=https://www.facebook.com/123...`

**Root cause**: n8n Google Sheets node v4.5 truyền value `=https://...` vào Sheets API với `userEnteredValue=FORMULA` → Sheet parse `https://` như formula → ERROR. Pattern cũ `=https://www.facebook.com/{{ ... }}` chạy ổn ở v4.0 nhưng FAIL ở v4.5.

**Fix**: 
```
# CŨ (v4.0 OK, v4.5 FAIL):
=https://www.facebook.com/{{ $('Post FB').item.json.post_id }}

# MỚI (v4.5 OK):
{{ "https://www.facebook.com/" + $('Post FB').item.json.post_id }}
```

Bỏ dấu `=` đầu, dùng string concatenation trong expression. n8n vẫn evaluate `{{ }}` mà không truyền dấu `=` vào sheet.

**Áp dụng vào script**: file `01_deploy_autopost.sh`, node `Update STATUS Done`, field `FB_POST_URL`.

---

### Bug #12: FB Post FB output structure misread

**Symptom**: Comment Link node fail với "Bad request - Object with ID 'undefined' does not exist"

**Root cause**: Tao đoán sai output FB Graph `/photos` POST. Output thật là FLAT:
```json
{
  "id": "122096580626340308",
  "post_id": "<PAGE_ID>_<STORY_ID>"
}
```

KHÔNG phải `data[1].id` (đó là response format khi GET `/photos` trả về list).

**Fix expression**:
```
# Comment Link → Node field:
{{ $('Post FB').item.json.post_id }}

# Update STATUS → FB_POST_URL:
{{ "https://www.facebook.com/" + $('Post FB').item.json.post_id }}
```

**Note**: `id` là photo_id, `post_id` là Page_ID + "_" + Story_ID. Dùng `post_id` cho URL bài đăng đầy đủ.

---

### Bug #13: FB Comment Link thiếu Query Parameter `message`

**Symptom**: Method POST + Node post_id + Edge comments → FB trả "The post is empty. Please enter a message to share."

**Root cause**: n8n FB Graph node POST `/{post_id}/comments` cần truyền field `message` qua **Query Parameters**, KHÔNG phải Body. Form mặc định không có Query Parameters → mày phải Add option → Query Parameters → Add Parameter.

**Fix**: Trong node Comment Link:
- Method: **POST**
- Node: `{{ $('Post FB').item.json.post_id }}`
- Edge: `comments`
- **Add option → Query Parameters → Add Parameter**:
  - Name: `message`
  - Value: `{{ $('Build Caption').item.json.cta }} 👇\n{{ $('Build Caption').item.json.comment_link }}`

**Pattern comment tự nhiên** (CTA + emoji + link) thay vì link trống:
```
Calculator tự tính khẩu phần đúng cho mày tại link 👇
https://yenmachquakeroats.net/tinh-yen-mach-giam-can/
```

Click rate cao hơn, đỡ giống bot.

---

### Bug #14: FB Post FB thiếu Query Parameter `caption`

**Symptom**: Bài lên FB chỉ có ảnh, không có caption (text body) → caption không hiện

**Root cause**: Tương tự Bug #13. n8n FB Graph node POST `/{page_id}/photos` cần `caption` qua Query Parameters. Nếu không add → ảnh post lên nhưng không có text.

**Fix**: Trong node Post FB:
- Method: **POST**
- Edge: `photos`
- Send Binary File: **ON**, Input Binary Field: `data`
- **Add option → Query Parameters → Add Parameter**:
  - Name: `caption`
  - Value: `{{ $json.caption }}`

**Áp dụng vào script**: file `01_deploy_autopost.sh`, đảm bảo node Post FB có sẵn Query Parameters trong JSON config (KHÔNG để user phải tự add tay).

---

### Bug #15: User edit field expression sai biến → silent fail

**Symptom**: Workflow chạy không lỗi nhưng comment chứa CTA empty/wrong

**Root cause**: User paste expression vào field Node của Comment Link bằng tay, paste nhầm biến (ví dụ paste `comment_link` vào Node thay vì `post_id`) → workflow vẫn chạy nhưng gọi sai endpoint → output sai

**Fix preventive**: Mọi expression QUAN TRỌNG phải nằm trong file `.sh` deploy, KHÔNG yêu cầu user paste tay. Nếu phải paste tay thì in rõ trong INFO output:
```
[NEXT STEPS]
- Node Comment Link: field Node phải là {{ $('Post FB').item.json.post_id }}
- Node Comment Link: Query Param 'message' phải có value đúng
```

**Áp dụng**: Update script `01_deploy_autopost.sh` để pre-fill Query Parameters trong JSON, user không cần Add option tay.

---

## D. SCRIPT IMPROVEMENTS — phải áp dụng cho site MỚI

Khi build script `.sh` cho site mới, học từ yenmach session:

### D1. Pre-fill Query Parameters trong workflow JSON

```javascript
// Node Post FB (trong workflow JSON):
{
  "parameters": {
    "graphApiVersion": "v20.0",
    "node": "$FB_PAGE_ID",
    "edge": "photos",
    "httpRequestMethod": "POST",
    "sendBinaryData": true,
    "binaryPropertyName": "data",
    "options": {
      "queryParameters": {
        "parameter": [
          {"name": "caption", "value": "={{ \$json.caption }}"}
        ]
      }
    }
  }
}

// Node Comment Link:
{
  "parameters": {
    "graphApiVersion": "v20.0",
    "node": "={{ \$('Post FB').item.json.post_id }}",
    "edge": "comments",
    "httpRequestMethod": "POST",
    "options": {
      "queryParameters": {
        "parameter": [
          {"name": "message", "value": "={{ \$('Build Caption').item.json.cta }} 👇\n{{ \$('Build Caption').item.json.comment_link }}"}
        ]
      }
    }
  }
}
```

### D2. Update STATUS Done dùng string concat

```javascript
// FB_POST_URL field:
"FB_POST_URL": "={{ \"https://www.facebook.com/\" + \$('Post FB').item.json.post_id }}"

// KHÔNG dùng: "=https://www.facebook.com/{{ ... }}"
```

### D3. Schedule Trigger phải có cronExpression rõ ràng

```javascript
// CHUẨN:
"rule": {"interval": [{"field": "cronExpression", "expression": "0 8 * * *"}]}

// KHÔNG để: "rule": {"interval": [{"field": "minutes"}]}  // sẽ default mỗi 1 phút
```

### D4. Build Caption phải pass đầy đủ field xuống

```javascript
// Trong node Build Caption (Code node):
return [{
  json: {
    stt: row.STT,
    caption: caption,
    image_prompt: imagePrompt,
    comment_link: row.COMMENT_LINK,
    cta: row.CTA  // ← THIẾU SẼ FAIL khi Comment Link cần dùng
  }
}];
```

---

## E. DEPLOYMENT FLOW chuẩn cho site mới

```
1. User cung cấp đủ A1-A7 (input checklist)
2. Tao fetch sitemap qua web_fetch (nếu domain accessible) hoặc user paste sitemap content
3. Verify URL list, classify theo intent
4. Build TSV 90 row → self-check (pillar/persona/forbidden/URL valid)
5. Build 3 file .sh với credentials đã pre-fill
6. Test bash syntax (`bash -n file.sh`)
7. Move ra /mnt/user-data/outputs + present_files
8. Note rõ pre-requisite (tạo tab sheet `replied_comments`, `replied_messages`)
9. User chạy bash 01 trước, verify bài thật trên FB → bash 02 → bash 03
10. Mỗi bug user gửi → check theo Bug #11-#15 trước, không có thì debug mới
```

### Pre-flight check trước deploy

```
- [ ] N8N_API_KEY chưa expired (decode JWT exp claim)
- [ ] FB credential trong n8n có Page Access Token long-lived (60 ngày), không phải short-lived
- [ ] FB Page Permission có pages_messaging + pages_messaging_subscriptions (cho file 3)
- [ ] Sheet ID accessible với Google Sheets credential SMQq58IbTapPdAQL
- [ ] Tab `<site>_post` có sẵn 90 row + header 15 cột
- [ ] Tab `replied_comments` (tạo trước file 2 active)
- [ ] Tab `replied_messages` (tạo trước file 3 active)
```

---

## F. YENMACH PROJECT CONFIG (snapshot)

Để reference khi cần debug hoặc nhân bản:

| Field | Value |
|---|---|
| Site | https://yenmachquakeroats.net |
| Sitemap | https://yenmachquakeroats.net/wp-sitemap.xml |
| Persona writer | Hạnh, 32t Hà Nội, mẹ bỉm bé Minh 2t, kế toán, sau sinh giảm 8kg/4 tháng |
| Page ID | `<FB_PAGE_ID>` |
| FB Cred ID | `<FB_CRED_ID>` |
| FB Cred Name | `Yenmach` |
| Sheet ID | `<SHEET_ID>` |
| Tab Post | `yenmach_post` (90 bài, 15 cột) |
| Tab Comment | `replied_comments` (7 cột) |
| Tab Message | `replied_messages` (8 cột) |
| Schedule | `0 8 * * *`, `0 12 * * *`, `0 20 * * *` (8h/12h/20h) |
| Personas | mebim_giamcan / vanphong_eatclean / mebim_chobe (30 bài/persona) |
| Top SP | uni Úc 59k, DK Harvest combo 3kg 159k, Hafer Flocken 21.5k, Calbee 127.5k |
| Top blog | yen-mach-co-giam-can-khong, overnight-oats-5-cong-thuc, chao-yen-mach-cho-be-an-dam, tinh-yen-mach-giam-can |
| Status | ✅ Auto Post deployed (3 bài/ngày), Reply Comment + Reply Message pending test |

---

## G. CTA PATTERN cho comment tự nhiên (mới)

Mới phát hiện ở session yenmach: comment chỉ có link trống nhìn như bot. Pattern mới:

```
{CTA từ sheet} 👇
{COMMENT_LINK}
```

Ví dụ:
```
Công thức overnight oats tôi đang dùng tại link dưới 👇
https://yenmachquakeroats.net/overnight-oats-5-cong-thuc/
```

→ Click rate cao hơn, ít bị đánh dấu spam, giống người thật share blog.

Áp dụng cho TẤT CẢ fanpage, KHÔNG chỉ yenmach. Update template Comment Link node trong tất cả script auto post mới.
