# Manual GitHub Repository Setup Guide

Оскільки GitHub CLI не встановлено, виконайте наступні кроки вручну:

## 📋 Крок 1: Створення репозиторію на GitHub

1. Перейдіть на https://github.com/new
2. Введіть назву репозиторію: `oleksandrai_app_v2`
3. Опис: `OleksandrAi Android application v2 with AI assistant, voice mode, and multi-language support`
4. Виберіть **Public**
5. Не обирайте README, .gitignore або license
6. Натисніть **Create repository**

## 📋 Крок 2: Налаштування локального git

Відкрийте термінал/PowerShell в папці проекту і виконайте:

```powershell
# Встановіть віддалений репозиторій
git remote set-url origin https://github.com/YOUR_USERNAME/oleksandrai_app_v2.git

# Замініть YOUR_USERNAME на ваш GitHub username
```

## 📋 Крок 3: Додайте всі файли та зробіть коміт

```powershell
git add .
git commit -m "Initial commit: OleksandrAi Android v2

- AI assistant with voice mode
- Multi-language support (UA, EN, SK)
- Chat with temporary mode
- File attachments and camera integration
- System updates with automatic checking
- Modern UI with dark theme"
```

## 📋 Крок 4: Push в GitHub

```powershell
git branch -M main
git push -u origin main
```

Введіть ваш GitHub username і password (або personal access token).

## 📋 Крок 5: Перевірте GitHub Actions

1. Перейдіть на https://github.com/YOUR_USERNAME/oleksandrai_app_v2/actions
2. Ви побачите workflow "Build OleksandrAi Android APK"
3. Він автоматично запуститься через кілька хвилин
4. Клікніть на workflow, щоб побачити прогрес

## 📋 Крок 6: Завантажте APK

Після успішного білду:
1. Клікніть на завершений workflow
2. Знайдіть секцію "Artifacts"
3. Завантажте "oleksandrai-app-apk-local"
4. Відкрийте zip файл і знайдіть APK

## 📋 Крок 7: Отримайте SHA256

1. В завантаженому файлі знайдіть "release-info"
2. Відкрийте release_info.md
3. SHA256 буде вказаний там

## 🎯 Після цього:

1. Створіть папку `apks/` в `oleksandrai_update_site/`
2. Перейменуйте `version_data.txt` → `version.json`
3. Скопіюйте APK в `oleksandrai_update_site/apks/oleksandrai_app_v2_1.2.0.apk`
4. Налаштуйте Netlify для appoaiupdate.netlify.app