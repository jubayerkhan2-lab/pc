# PC & Workspace Bootstrap (`pc`)

নতুন Windows পিসিতে এক কমান্ডে পুরো ডেভেলপমেন্ট এনভায়রনমেন্ট, Antigravity, AI Router, DeepSeek Harness, Docker স্ট্যাক, এবং সব GitHub প্রজেক্ট সেটআপ করার মূল (Main) রিপোজিটরি।

## ফোল্ডার কাঠামো (`F:\`)
- `F:\pc\` — বুটস্ট্র্যাপ স্ক্রিপ্ট, `repos.json` মেনিফেস্ট, `antigravity-config/`, `dsh-profiles/`, এবং `shared-brain/`
- `F:\secrets\` — প্রাইভেট `.env` সিক্রেট ভল্ট
- `F:\docker\` — `ai-router`, `hermes-telegram-stack`, `n8n-telegram-with-gemini`
- `F:\Projects\` — সব আলাদা আলাদা প্রজেক্ট রিপোজিটরি

## নতুন পিসিতে কীভাবে ব্যবহার করবেন
```powershell
git clone https://github.com/jubayerkhan2-lab/pc.git F:\pc
cd F:\pc
.\setup.ps1
```

### `setup.ps1` কীভাবে কাজ করে (১১ ধাপ)
- শুরুতেই জিজ্ঞেস করে কোন ধাপগুলো চালাবেন এবং কোনগুলো বাদ দেবেন (`Y/n`)।
- যেকোনো ধাপের আগে `(R)un / (S)kip / (P)ause` দিয়ে থামানো যায়; `.setup-state.json`-এ স্টেট সেভ থাকে, তাই পরে আবার চালালে সেখান থেকেই শুরু হয়।

1. **Base Tools:** Git, GitHub CLI (`gh`), Python ইনস্টল ও GitHub লগইন।
2. **Antigravity IDE:** Antigravity ইনস্টল।
3. **PC AI Router (অস্থায়ী):** Docker আসার আগেই Python দিয়ে পোর্ট `:4100`-এ `ai-router` চালু।
4. **DeepSeek Harness & Codvian:** `.dsh` প্রোফাইল রিস্টোর ও Codvian এক্সটেনশন ইনস্টল (দুটোই `http://localhost:4100/v1`-এ যুক্ত)।
5. **Memory & Skills:** `shared-brain` ক্লোন এবং Antigravity-এর `skills/`, `rules/`, `config.json`, `mcp_config.json` রিস্টোর।
6. **Docker Desktop:** ইনস্টল ও চালু হওয়া পর্যন্ত অপেক্ষা।
7. **AI Router Handoff (PC → Docker):** পিসির অস্থায়ী AI Router বন্ধ করে Docker-এ `ai-router` (`:4100`) চালু।
8. **Telegram Bot & Hermes:** Docker-এ প্রথমে `telegram-model-bot`, তারপর `hermes` চালু।
9. **Rest of Docker:** `n8n-telegram-with-gemini` (n8n, Postgres, SearXNG, Telegram Poller) চালু।
10. **Projects:** `F:\Projects\`-এ সব প্রজেক্ট ক্লোন।
11. **Daily 4:00 AM Sync:** `register-sync-task.ps1` দিয়ে প্রতিদিন ভোর ৪টার অটো-সিঙ্ক সেটআপ।

## টু-ওয়ে অটো-সিঙ্ক (`sync-github.ps1`)
- প্রতিদিন ভোর **৪:০০ AM**-এ `FDrive-Daily-GitHub-Sync` টাস্কটি চলে (অথবা ম্যানুয়ালি `.\sync-github.ps1` চালানো যায়)।
- পিসির পরিবর্তন GitHub-এ পুশ করে, GitHub-এর পরিবর্তন পিসিতে `pull --rebase` করে আনে, এবং নতুন ফোল্ডার/repo তৈরি হলে অটোমেটিক `repos.json` ও GitHub Project (`pc` / `docker` / `workspace`)-এ যুক্ত করে।
