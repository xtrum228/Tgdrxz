# TGChat

1. supabase.com -> New project -> SQL Editor -> вставь setup.sql -> Run
2. Authentication -> Providers -> Email -> выключи "Confirm email"
3. Project Settings -> API: скопируй Project URL и anon public key
4. GitHub репо -> Settings -> Secrets and variables -> Actions:
   SUPABASE_URL = Project URL
   SUPABASE_KEY = anon public key
5. Залей все файлы в репо -> вкладка Actions -> Build APK -> скачай tgchat-apk
