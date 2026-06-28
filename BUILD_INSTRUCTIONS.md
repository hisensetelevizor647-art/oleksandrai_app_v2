# OleksandrAi Android Build Instructions

## 📋 Що створено:

### ✅ GitHub Workflow (`.github/workflows/build.yml`)
- Автоматичний білд при push в main branch
- Генерація SHA256 для перевірки цілісності
- Завантаження APK як artifact
- 30-денне зберігання файлів

### ✅ Локальні скрипти білду:
- `build.bat` - для Windows CMD
- `build.sh` - для Mac/Linux
- `build.ps1` - для PowerShell
- `simple_build.ps1` - простий PowerShell скрипт

### ✅ Система оновлень:
- Сайт в `oleksandrai_update_site/`
- Перевірка оновлень в додатку
- Мультимовна підтримка (UA, EN, SK)

## 🚀 Як білдити локально:

### Вариант 1: PowerShell (рекомендовано для Windows)
```powershell
powershell -ExecutionPolicy Bypass -File simple_build.ps1
```

### Вариант 2: CMD
```cmd
build.bat
```

### Вариант 3: Ручний білд
```cmd
flutter pub get
flutter build apk --release
```

## 📦 GitHub Workflow:

1. **Створіть репозиторій на GitHub**
2. **Додайте файли в репозиторій**
3. **Пуш в main branch**
4. **GitHub Actions автоматично збудить APK**
5. **Завантажте artifact з GitHub Actions**

## 🔐 SHA256 для цілісності:

Після білду SHA256 буде доступний:
- В GitHub Actions artifact info
- В локальному `build_info.txt`
- Для перевірки цілісності завантаженого файлу

## 📂 Де знайти APK після білду:

**Windows:**
```
build\app\outputs\flutter-apk\app-release.apk
```

**Mac/Linux:**
```
build/app/outputs/flutter-apk/app-release.apk
```

## 🔄 Оновлення версії:

1. Змініть версію в `pubspec.yaml`
2. Збілдіть новий APK
3. Скопіюйте в `oleksandrai_update_site/apks/`
4. Оновіть `oleksandrai_update_site/version_data.txt`
5. Залийте на Netlify

## 🌐 Налаштування сайту оновлень:

1. Створіть папку `apks/` в `oleksandrai_update_site/`
2. Переіменуйте `version_data.txt` → `version.json`
3. Додайте поточний APK як `oleksandrai_app_v2_1.2.0.apk`
4. Розмістіть на Netlify з доменом `appoaiupdate.netlify.app`

## 📝 Поточна версія:

**Version:** 1.2.0  
**Version Code:** 26051402  
**Шлях до оновлення сайту:** `appoaiupdate.netlify.app`