# BlueSix YouTube Audio Bridge (v1.1.0)

Python stdlib HTTP bridge (`yt-dlp` + `ffmpeg`) ที่ใช้แปลงเพลง YouTube เป็น `.mp3` สำหรับ `BlueSix_YouTube.lua` รองรับทั้ง **Cloud 24/7 (Docker)** และ **Local Windows (HTTP + File IPC)**.

> **หมายเหตุ:** GitHub ไม่สามารถรันเซิร์ฟเวอร์ Python/ffmpeg โดยตรงได้ แต่สามารถเชื่อมต่อ Repo นี้กับ Cloud Host ด้านล่างเพื่อ Deploy และรัน 24/7 ได้

---

## 1. Deploy แบบ Cloud 24/7

### ตัวเลือก A: Render (1-Click Blueprint)
[![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/EQWTQWSd/BlueSix-Library)

- ใช้ `render.yaml` ที่ root ของ repo (`rootDir: yt-bridge`, `healthCheckPath: /health`)
- **ข้อควรรู้:** แพ็กเกจ Render Free จะ sleep หลังไม่มีการใช้งาน ~15 นาที (ตื่นใหม่ใช้ ~30–50 วินาที) สามารถตั้ง [UptimeRobot](https://uptimerobot.com/) หรือ cron-job ยิง `GET https://<your-app>.onrender.com/health` ทุก 10–14 นาทีเพื่อลดการ sleep

### ตัวเลือก B: Hugging Face Spaces (Docker, แนะนำสำหรับ Free 24/7)
1. สร้าง Space ใหม่ เลือก SDK = **Docker** (Free CPU Basic)
2. อัปโหลดไฟล์ในโฟลเดอร์ `yt-bridge/` (`BlueSix_YT_Bridge.py`, `Dockerfile`, `.dockerignore`)
3. พร้อมใช้งานทันที — Container ใช้ **non-root UID 1000** และฟังที่พอร์ต **`7860`** ตามมาตรฐาน HF Spaces (ไม่หลับนานสุด 48 ชม.)

### ตัวเลือก C: Koyeb / Railway
- เชื่อม GitHub repo `EQWTQWSd/BlueSix-Library`
- ตั้ง **Root Directory** = `yt-bridge` และ **Builder** = `Dockerfile`
- ระบบจะอ่าน `PORT` จาก environment variable ให้อัตโนมัติ

---

## 2. Environment Variables (ตัวเลือกเพิ่มเติม)

| ตัวแปร | ค่าเริ่มต้น | คำอธิบาย |
| --- | --- | --- |
| `YT_CLOUD` | `1` (ใน Docker) | เปิดโหมด Cloud (bind `0.0.0.0`, ปิด File IPC, เก็บแคชที่ `/tmp/bluesix_yt_cache`) |
| `PORT` | `7860` (Cloud) / `17420` (Local) | พอร์ต HTTP server |
| `YT_COOKIES_B64` | *(ว่าง)* | Base64 ของไฟล์ `cookies.txt` สำหรับแก้ YouTube บล็อก IP Datacenter (*"Sign in to confirm you're not a bot"*) |
| `YT_COOKIES_FILE` | *(ว่าง)* | พาธไปยังไฟล์ `cookies.txt` โดยตรง |
| `YT_EXTRACTOR_ARGS` | *(ว่าง)* | เช่น `youtube:player_client=web,tv` ส่งต่อให้ `yt-dlp --extractor-args` |
| `YT_PROXY` | *(ว่าง)* | Proxy URL ส่งต่อให้ `yt-dlp --proxy` |
| `YT_API_KEY` | *(ว่าง)* | ถ้าตั้งค่า จะบังคับตรวจ `X-API-Key` (หรือ `?key=...`) ในทุก endpoint ยกเว้น `/` และ `/health` |
| `MAX_DURATION_SEC` | `1800` | ความยาววิดีโอสูงสุด (วินาที) |
| `MAX_CACHED_FILES` | `60` | จำนวนไฟล์ MP3 สูงสุดในแคช |

---

## 3. การตั้งค่าใน `BlueSix_YouTube.lua`

เลือกตั้งค่าแบบใดก็ได้ 1 อย่าง:
1. ใส่ URL ที่ได้จาก Cloud ลงในตัวแปรด้านบนของไฟล์ `BlueSix_YouTube.lua`:
   ```lua
   local CLOUD_BRIDGE_URL = "https://bluesix-yt-bridge.onrender.com"
   local CLOUD_BRIDGE_API_KEY = "" -- ถ้าตั้ง YT_API_KEY บน Cloud
   ```
2. หรือกำหนดก่อนรันสคริปต์:
   ```lua
   getgenv().BlueSix_YT_Bridge = "https://bluesix-yt-bridge.onrender.com"
   getgenv().BlueSix_YT_ApiKey = "" -- ถ้ามี
   ```
3. หรือบันทึกในไฟล์ `BlueSix/yt_config.json` ใน Workspace ของ executor:
   ```json
   {
     "bridgeUrl": "https://bluesix-yt-bridge.onrender.com",
     "apiKey": ""
   }
   ```

> หาก Local Bridge (`127.0.0.1:17420`) เปิดอยู่ สคริปต์จะใช้ **Local ก่อนอัตโนมัติ** (เร็วกว่าและไม่โดน YouTube บล็อก IP Datacenter) และสลับไปใช้ **Cloud** ทันทีเมื่อไม่มี Local Bridge

---

## Endpoints
- `GET /` , `GET /health` , `HEAD /health` — ตรวจสถานะ (`ok`, `version`, `mode`, `ytdlp`, `ffmpeg`, `cookies`)
- `GET /search?q=<query>&limit=10` — ค้นหาวิดีโอ YouTube
- `GET /info?id=<id|url>` — ข้อมูลชื่อ/ช่อง/รูปปก
- `GET /audio?id=<id|url>[&raw=1]` — แปลงเป็น MP3 (ใส่ `raw=1` เพื่อดาวน์โหลดไบต์ MP3)
- `GET /thumb?id=<id|url>[&raw=1]` — รูปปกวิดีโอ

## Local CLI Usage
```bash
python BlueSix_YT_Bridge.py
# หรือบังคับโหมด Cloud ทดสอบในเครื่อง
python BlueSix_YT_Bridge.py --cloud --port 7860
```
